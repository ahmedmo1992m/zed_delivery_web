const functions = require('firebase-functions/v1');
const { onCall } = require("firebase-functions/v2/https");
const { GoogleGenerativeAI } = require("@google/generative-ai");
const admin = require('firebase-admin');

admin.initializeApp();

let cachedConfig = null;

// --- 1. دالة رياضية لحساب المسافة بالكيلومتر بين نقطتين (Haversine Formula) ---
function getDistance(lat1, lon1, lat2, lon2) {
    const R = 6371; 
    const dLat = (lat2 - lat1) * Math.PI / 180;
    const dLon = (lon2 - lon1) * Math.PI / 180;
    const a = 
        Math.sin(dLat / 2) * Math.sin(dLat / 2) +
        Math.cos(lat1 * Math.PI / 180) * Math.cos(lat2 * Math.PI / 180) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
    const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
    return R * c; 
}

exports.zedChat = onCall({ region: "us-central1", memory: "1GiB" }, async (request) => {
    try {
        const { userId, message, sessionId, images,audio, deviceId, lat, lng } = request.data;
        if (!userId || !sessionId) throw new Error("Missing data");

        // فحص القائمة السوداء
        if (deviceId) {
            const blacklistDoc = await admin.firestore().collection('blacklist').doc(deviceId).get();
            if (blacklistDoc.exists) {
                return { 
                    status: "error", 
                    message: "Device is blocked",
                    uiMessage: "عفواً، تم تقييد وصولك لخدماتنا." 
                };
            }
        }
// 🛡️ بوابة الأمان المحدثة: التعامل مع الأوردرات المكتملة أو المقبولة
        const sessionRef = admin.firestore()
            .collection('conversations').doc(userId)
            .collection('user_sessions').doc(sessionId);
        
        const sessionDoc = await sessionRef.get();
        
     if (sessionDoc.exists) {
            const sessionData = sessionDoc.data();

            // 🛡️ بوابة الأمان: التعامل مع الأوردرات المكتملة أو الملغية
            if (sessionData.status === 'completed' || sessionData.status === 'canceled') {
                
                let blockMsg = "";
                if (sessionData.status === 'completed') {
                    blockMsg = "✅ يافندم المندوب سلم الأوردر بالفعل. لو فيه أي مشكلة كلم خدمة العملاء، ولو عاوز تعمل أوردر جديد دوس على زر الإضافة (+) من أعلى الصفحة.";
                } else {
                    blockMsg = "❌ يافندم الطلب ده ملغي. لعمل طلب جديد، يرجى الضغط على علامة (+) بالأعلى.";
                }
                
                await sessionRef.update({
                    messages: admin.firestore.FieldValue.arrayUnion(
                        { role: 'user', content: message || "محاولة إرسال بعد الإغلاق", timestamp: new Date() },
                        { role: 'model', content: blockMsg, timestamp: new Date() }
                    ),
                    lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                });

                const userDoc = await admin.firestore().collection('users').doc(userId).get();
                const fcmToken = userDoc.data()?.fcmToken;
                if (fcmToken) {
                    await admin.messaging().send({
                        notification: { 
                            title: 'تنبيه من بِـنْجـز ⚠️', 
                            body: sessionData.status === 'completed' ? 'الطلب مكتمل' : 'الطلب ملغي' 
                        },
                        token: fcmToken
                    });
                }
                return { status: "success", response: blockMsg };
            }

            // 2. لو الأوردر لسه مع المندوب (Accepted)
            if (sessionData.isOrderFinalized === true) {
                await sessionRef.update({
                    messages: admin.firestore.FieldValue.arrayUnion({
                        role: 'user',
                        content: message,
                        timestamp: new Date()
                    }),
                    lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                });
                return { status: "success", response: "" }; 
            }
        }
       // --- 2. منطق جلب المدن ديناميكياً من Firestore وفحص النطاق ---
        let cityKey = null;
        let activeSystemPrompt = null;

        if (lat && lng) {
            // جلب كل إعدادات المدن من كوليكشن locations_config
            const locationsSnap = await admin.firestore().collection('locations_config').get();
            
            for (const doc of locationsSnap.docs) {
                const cityData = doc.data();
                // حساب المسافة بين موقع العميل وسنتر المدينة (بالكيلومتر)
                const distance = getDistance(lat, lng, cityData.lat, cityData.lng);
                
                // التأكد من أن المسافة ضمن النطاق المسموح (نحول radius من متر لـ كم)
                const allowedRadiusKm = cityData.radius / 1000; 

                if (distance <= allowedRadiusKm) {
                    cityKey = doc.id; // مثلاً 'mansoura' أو 'nabaruh'
                    activeSystemPrompt = cityData.systemPrompt;
                    break; // وجدنا المدينة، نوقف اللوب
                }
            }
        }

        if (!cityKey) {
            return { 
                status: "error", 
                message: "Out of range",
                uiMessage: "عفواً، بِـنْجـز لا يغطي منطقتك حالياً. نحن نخدم المنصورة، نبروه، والقرى المجاورة فقط." 
            };
        }
       

        // جلب الإعدادات العامة
        if (!cachedConfig) {
            const configSnap = await admin.firestore().collection('ai_config').doc('zed_settings').get();
            if (!configSnap.exists) throw new Error("Config not found!");
            cachedConfig = configSnap.data();
        }

      if (!activeSystemPrompt) activeSystemPrompt = cachedConfig.systemPrompt;

        let userPreference = "";
        const userDoc = await admin.firestore().collection('users').doc(userId).get();
        if (userDoc.exists && userDoc.data().user_preference) {
            userPreference = userDoc.data().user_preference;
        }

        const { apiKey, modelName } = cachedConfig;
        const genAI = new GoogleGenerativeAI(apiKey);

        const userContext = `\n[CURRENT_USER_DATA]: ${userPreference || "No saved data"}\n`;
        const locationContext = `\n[LOCATION_INFO]: العميل حالياً في مدينة ${cityKey}. رد بلهجتها.\n`;
        const visionPrompt = `\nتعليمات الصور: استخرج البيانات من الصور. لو فيه بيانات ناقصة للراسل أو المستلم، استعن ببيانات المستخدم المتاحة: ${userPreference}.\n`; 
        
        const finalSystemInstruction = activeSystemPrompt + userContext + locationContext + visionPrompt;

        const model = genAI.getGenerativeModel({
            model: modelName,
            systemInstruction: finalSystemInstruction
        }, { apiVersion: 'v1beta' });

        const generationConfig = { temperature: 0.3, topK: 1, topP: 1, maxOutputTokens: 4096 };

        let responseText = "";
        if (images && images.length > 0) {
            const imageParts = images.map(base64Str => ({ inlineData: { data: base64Str, mimeType: "image/jpeg" } }));
            const result = await model.generateContent([message || "حلل الصور واستخرج الأوردرات واسألني أأكد ولا لا", ...imageParts]);
            responseText = result.response.text();
        }
     // حط ده مكان الـ else القديمة وجزء الـ audio اللي حذفناه
else {
    // 1. هنجيب الهيستوري الأول عشان يفتكر
    const sessionRef = admin.firestore().collection('conversations').doc(userId).collection('user_sessions').doc(sessionId);
    const sessionDoc = await sessionRef.get();
    let history = (sessionDoc.exists && sessionDoc.data().messages) ? sessionDoc.data().messages.slice(-10) : [];
    let formattedHistory = history.map(msg => ({ role: msg.role === 'user' ? 'user' : 'model', parts: [{ text: msg.content || " " }] }));
    
    // 2. هنفتح الشات بالهيستوري
    const chat = model.startChat({ history: formattedHistory, generationConfig });

    if (audio && audio.length > 0) {
        // لو فيه صوت: هنبعت الصوت جوه الشات عشان يفتكر اللي قبله
        const audioPart = { inlineData: { data: audio, mimeType: "audio/m4a" } };
        const result = await chat.sendMessage([message || "اسمع الطلب ده", audioPart]);
        responseText = result.response.text();
    } else {
        // لو نص بس: هنبعت النص جوه الشات عادي
        const result = await chat.sendMessage(message || "أهلاً بك");
        responseText = result.response.text();
    }
}
        const jsonMatch = responseText.match(/\{[\s\S]*"customerAddress"[\s\S]*\}/);
        if (jsonMatch) {
            try {
                const extractedData = JSON.parse(jsonMatch[0].trim());
                const orders = Array.isArray(extractedData) ? extractedData : [extractedData];
                const batch = admin.firestore().batch();
                orders.forEach(orderData => {
                    const orderRef = admin.firestore().collection('client_orders').doc();
                    batch.set(orderRef, {
                        ...orderData,
                        status: "pending",
                        clientId: userId,
                        deviceId: deviceId || "unknown",
                        sessionId: sessionId,
                        createdAt: admin.firestore.FieldValue.serverTimestamp(),
customerLocation: { 
    latitude: lat, 
    longitude: lng 
}   ,      
});
                });
                await batch.commit();
                await admin.firestore().collection('users').doc(userId).set({ lastOrderDate: admin.firestore.FieldValue.serverTimestamp() }, { merge: true });
            } catch (e) { console.error("JSON Error:", e); }
        }

        const cleanResponse = responseText.replace(/\{[\s\S]*\}/g, '').replace(/```json|```/g, '').trim();
      

        await sessionRef.set({
            sessionId: sessionId,
            deviceId: deviceId || "unknown",
            lastUpdate: admin.firestore.FieldValue.serverTimestamp(),
            isDriverTyping: false,
            title: (!sessionDoc.exists || !sessionDoc.data().title) ? (message ? message.substring(0, 35) : "طلب جديد") : sessionDoc.data().title,
           messages: admin.firestore.FieldValue.arrayUnion(
    { 
        role: 'user', 
        content: message ? message : (audio ? "رسالة صوتية 🎙️✨   " : (images && images.length > 0 ? "🖼️ صور" : "طلب جديد")), 
        timestamp: new Date() 
    },
    { role: 'model', content: cleanResponse || "تمام يا فندم.", timestamp: new Date() }
)
        }, { merge: true });

        return { status: "success", response: cleanResponse, hasJson: !!jsonMatch };

    } catch (error) {
        console.error("Zed Chat Error:", error);
        return { status: "error", message: error.message };
    }
});

exports.onOrderAccepted = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const prevData = change.before.data();

        if (prevData.status === 'pending' && newData.status === 'accepted') {
            const { clientId, sessionId, agentName, agentPhone } = newData;

            if (clientId && sessionId && agentName) {
                const autoReply = `🚨 تواصل مع المندوب:  [${agentName}] استلم أوردرك. رقم التواصل: ${agentPhone}`;
try {
    const userDoc = await admin.firestore().collection('users').doc(clientId).get();
    const fcmToken = userDoc.data() ? userDoc.data().fcmToken : null;

    if (fcmToken) {
        const payload = {
            notification: {
                title: '🛵 المندوب في الطريق إليك!',
                body: `الكابتن ${agentName} استلم طلبك الآن. تقدر تتابعه من الشات.`,
            },
            data: {
                notification_type: 'order_accepted',
                sessionId: sessionId
            },
            android: { 
                priority: 'high', 
                notification: { 
                    sound: 'notification', // نفس اسم ملف الصوت عند المندوب
                    channelId: 'high_importance_channel' // نفس القناة القوية
                } 
            },
            token: fcmToken
        };
        await admin.messaging().send(payload);
    }
} catch (err) {
    console.error("Client Notification Error:", err);
}
                const sessionRef = admin.firestore()
                    .collection('conversations').doc(clientId)
                    .collection('user_sessions').doc(sessionId);

               await sessionRef.update({
    isOrderFinalized: true, // ضيف السطر ده عشان فلاتر يفهم فوراً
    status: 'accepted',    // و ده كمان
                    messages: admin.firestore.FieldValue.arrayUnion({
                        role: 'model',
                        content: autoReply,
                        timestamp: new Date()
                    }),
                    lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                });
            }
        }
        return null;
    });

// --- 3. الإشعارات وحالة الطيارين ---
async function sendFCMNotification(tokens, payload) {
    if (tokens.length === 0) return;
    try {
        await admin.messaging().sendEachForMulticast({
            tokens: tokens,
            notification: payload.notification,
            data: payload.data,
            android: payload.android,
            apns: payload.apns,
        });
    } catch (error) { console.error("FCM Error:", error); }
}

exports.updateAgentStatus = functions.https.onRequest(async (req, res) => {
    res.set('Access-Control-Allow-Origin', '*');
    if (req.method === 'OPTIONS') { res.status(204).send(''); return; }
    const { agentId, fcmToken, isOnline } = req.body;
    try {
        const agentRef = admin.firestore().collection('agents').doc(agentId);
        const updateData = { isOnline: isOnline };
        if (isOnline) updateData.fcmToken = fcmToken;
        else updateData.fcmToken = admin.firestore.FieldValue.delete();
        await agentRef.update(updateData);
        return res.status(200).send({ success: true });
    } catch (error) { return res.status(500).send(error.message); }
});

exports.sendNewOrderNotification = functions.firestore
    .document('{collectionId}/{orderId}')
    .onCreate(async (snap, context) => {
        const { collectionId, orderId } = context.params;
        if (collectionId !== 'client_orders' && collectionId !== 'orders') return null;

        const newOrder = snap.data();
try {
    const newOrder = snap.data();
    let query = admin.firestore().collection('agents').where('isOnline', '==', true);
    
    if (newOrder.manager_id) {
        query = query.where('manager_id', '==', newOrder.manager_id);
    }
    
    const onlineAgents = await query.get();
            
            const agentTokens = [];
            onlineAgents.forEach(doc => {
                const token = doc.data().fcmToken;
                if (token) agentTokens.push(token);
            });

            if (agentTokens.length > 0) {
                const payload = {
                    notification: {
                        title: '🔔 أبشر يابطل',
                        body: '  أوردر جديد متاح الآن،   .',
                    },
                    data: { order_id: orderId }
                };
                // الإرسال للمناديب
                await admin.messaging().sendEachForMulticast({ tokens: agentTokens, ...payload });
            }
        } catch (e) { console.error("Agent Notif Error:", e); }

        return null;
    });
exports.dailyReminderNotification = functions.pubsub.schedule('0 15 * * *')
    .timeZone('Africa/Cairo')
    .onRun(async (context) => {
        try {
            const usersSnapshot = await admin.firestore().collection('users').get();
            const promises = [];

            usersSnapshot.forEach(userDoc => {
                const userData = userDoc.data();
                const fcmToken = userData.fcmToken;

                if (fcmToken) {
                    const payload = {
                      notification: {
    title: ' "طلباتك في الانجاز  "  ! ⚡🫡',
    body: 'مشوارك علينا.. مناديبنا جاهزين يوصلوا لك أي حاجة  ! 🛵🤍',
},
                        data: {
                            notification_type: 'marketing_reminder'
                        },
                        android: {
                            // خليناها default عشان متعملش إزعاج وتظهر بهدوء
                            priority: 'normal', 
                            notification: {
                                // 'default' بتخلي الموبايل يستخدم رنة الرسايل العادية بتاعته
                                sound: 'default', 
                                // استخدم قناة مختلفة عن قناة الأوردرات القوية
                                channelId: 'default_channel' 
                            }
                        },
                        token: fcmToken
                    };
                    promises.push(admin.messaging().send(payload));
                }
            });

            console.log(`تم إرسال إشعارات التذكير الهادئة لـ ${promises.length} مستخدم`);
            return Promise.all(promises);
        } catch (error) {
            console.error("Daily Reminder Error:", error);
            return null;
        }
    });
    // وظيفة لإرسال إشعار للعميل عندما يرسل المندوب رسالة في الشات
exports.onDriverChatMessage = functions.firestore
    .document('conversations/{clientId}/user_sessions/{sessionId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        // التأكد من وجود رسائل جديدة
        if (!newData.messages || newData.messages.length <= (oldData.messages ? oldData.messages.length : 0)) {
            return null;
        }

        const lastMessage = newData.messages[newData.messages.length - 1];

        // نرسل الإشعار فقط إذا كان المرسل هو المندوب (driver)
        if (lastMessage.role === 'driver') {
            const clientId = context.params.clientId;
            const sessionId = context.params.sessionId;

            try {
                // جلب بيانات العميل للحصول على الـ FCM Token
                const userDoc = await admin.firestore().collection('users').doc(clientId).get();
                const fcmToken = userDoc.data() ? userDoc.data().fcmToken : null;

                if (fcmToken) {
                    const payload = {
                        notification: {
                            title: `💬 رسالة من المندوب: ${lastMessage.senderName || 'بِـنْجـز'}`,
                            body: lastMessage.content,
                        },
                        data: {
                            notification_type: 'new_chat_message',
                            sessionId: sessionId,
                            clientId: clientId
                        },
                        android: {
                            priority: 'high',
                            notification: {
                                sound: 'default',
                                channelId: 'high_importance_channel'
                            }
                        },
                        token: fcmToken
                    };
                    await admin.messaging().send(payload);
                    console.log(`Notification sent to client: ${clientId}`);
                }
            } catch (err) {
                console.error("Error sending chat notification:", err);
            }
        }
        return null;
    });
    // وظيفة لإرسال إشعار للمندوب عندما يرسل العميل رسالة في الشات
exports.onUserChatMessage = functions.firestore
    .document('conversations/{clientId}/user_sessions/{sessionId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        // 1. التأكد من وجود رسائل جديدة
        if (!newData.messages || newData.messages.length <= (oldData.messages ? oldData.messages.length : 0)) {
            return null;
        }

        const lastMessage = newData.messages[newData.messages.length - 1];

        // 2. نرسل الإشعار فقط إذا كان المرسل هو العميل (user)
        if (lastMessage.role === 'user') {
            const sessionId = context.params.sessionId;

            try {
                // 3. البحث عن الأوردر النشط المرتبط بهذا الـ SessionId لجلب بيانات المندوب
                // بنبحث في كوليكشن client_orders عن الأوردر اللي العميل شغال عليه حالياً
                const orderQuery = await admin.firestore()
                    .collection('client_orders')
                    .where('sessionId', '==', sessionId)
                    .where('status', '==', 'accepted') // المندوب قبله فعلاً
                    .limit(1)
                    .get();

                if (!orderQuery.empty) {
                    const orderData = orderQuery.docs[0].data();
                    const agentId = orderData.assignedAgentPhone; // رقم تليفون المندوب (المستخدم كـ ID)

                    if (agentId) {
                        // 4. جلب الـ Token الخاص بالمندوب
                        const agentDoc = await admin.firestore().collection('agents').doc(agentId).get();
                        const agentFcmToken = agentDoc.data() ? agentDoc.data().fcmToken : null;

                        if (agentFcmToken) {
                            const payload = {
                                notification: {
                                    title: `💬 رسالة من العميل`,
                                    body: lastMessage.content,
                                },
                                data: {
                                    notification_type: 'new_chat_message_to_agent',
                                    sessionId: sessionId,
                                    clientId: context.params.clientId
                                },
                                android: {
                                    priority: 'high',
                                    notification: {
                                        sound: 'notification', // صوت إشعار المندوب القوي
                                        channelId: 'high_importance_channel'
                                    }
                                },
                                token: agentFcmToken
                            };
                            await admin.messaging().send(payload);
                            console.log(`Notification sent to agent: ${agentId}`);
                        }
                    }
                }
            } catch (err) {
                console.error("Error sending chat notification to agent:", err);
            }
        }
        return null;
    });
  exports.onOrderCompleted = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const prevData = change.before.data();

        // 1. التأكد أن الطلب تم تسليمه للتو
        if (prevData.status !== 'completed' && newData.status === 'completed') {
            const { clientId, sessionId, manager_id, order_price } = newData;

            // 2. تحديث رصيد المدير (داخل Transaction لضمان الأمان)
            if (manager_id && order_price) {
                const managerRef = admin.firestore().collection('managers').doc(manager_id);
                
                await admin.firestore().runTransaction(async (transaction) => {
                    const managerDoc = await transaction.get(managerRef);
                    if (!managerDoc.exists) return;

                    const currentEarnings = managerDoc.data().totalEarnings || 0;
                    // إضافة سعر الأوردر الحالي لإجمالي أرباح المدير
                    transaction.update(managerRef, {
                        totalEarnings: currentEarnings + parseFloat(order_price)
                    });
                });
            }

            const completionMsg = '✅ تم تسليم طلبك بنجاح . لو في مشكلة كلم خدمة العملاء   . المحادثة مغلقة الآن، لعمل طلب جديد استخدم زر الإضافة (+) من أعلى الصفحة وشكرا لاستخدامك بِـنْجـز  .';
            try {
                // 1. قفل الشات وإضافة رسالة النظام داخل الشات فوراً
                await admin.firestore()
                    .collection('conversations').doc(clientId)
                    .collection('user_sessions').doc(sessionId)
                    .update({ 
                        status: 'completed',
                        messages: admin.firestore.FieldValue.arrayUnion({
                            role: 'model',
                            content: completionMsg,
                            timestamp: new Date()
                        }),
                        lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                    });

                // 2. إرسال إشعار التسليم النهائي للموبايل
                const userDoc = await admin.firestore().collection('users').doc(clientId).get();
                const fcmToken = userDoc.data()?.fcmToken;

                if (fcmToken) {
                    await admin.messaging().send({
                        notification: {
                            title: '✅ تم التسليم بنجاح',
                            body: completionMsg,
                        },
                        token: fcmToken
                    });
                }
            } catch (err) {
                console.error("Order completion error:", err);
            }
        }
        return null;
    });
    exports.onOrderCancelled = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        // لو الحالة اتغيرت وبقت canceled
        if (oldData.status !== 'canceled' && newData.status === 'canceled') {
            const { clientId, sessionId } = newData;
            const cancellationMsg = '❌ يافندم تم إلغاء طلبك. لو عندك استفسار تقدر تواصل مع الدعم الفني. المحادثة مغلقة الآن، لعمل طلب جديد استخدم زر الإضافة (+) من أعلى الصفحة.';

            try {
                // 1. قفل الجلسة وتغيير حالتها لـ canceled وإضافة رسالة النظام
                await admin.firestore()
                    .collection('conversations').doc(clientId)
                    .collection('user_sessions').doc(sessionId)
                    .update({ 
                        status: 'canceled',
                        messages: admin.firestore.FieldValue.arrayUnion({
                            role: 'model',
                            content: cancellationMsg,
                            timestamp: new Date()
                        }),
                        lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                    });

                // 2. إرسال إشعار للعميل يبلغه بالإلغاء
                const userDoc = await admin.firestore().collection('users').doc(clientId).get();
                const fcmToken = userDoc.data()?.fcmToken;

                if (fcmToken) {
                    await admin.messaging().send({
                        notification: {
                            title: '❌ تم إلغاء الطلب',
                            body: 'نعتذر منك، تم إلغاء طلبك الحالي.',
                        },
                        data: {
                            notification_type: 'order_canceled',
                            sessionId: sessionId
                        },
                        token: fcmToken
                    });
                }
            } catch (err) {
                console.error("Order cancellation error:", err);
            }
        }
        return null;
    });
     exports.sendAssignedNotification = functions.https.onCall(async (data, context) => {
        const { agentToken, orderId } = data;
    
        const message = {
            token: agentToken,
            notification: {
                title: '🚨 أوردر جديد تم إسناده لك!',
                body: 'المدير أسند لك أوردر جديد الآن، افتح التطبيق للتفاصيل.',
            },
            android: {
                priority: 'high', // مهم جداً عشان يظهر فوق أي تطبيق تاني
                notification: {
                    sound: 'notification', // لازم الملف ده يكون موجود في مجلد الـ raw في تطبيق المندوب
                    channelId: 'high_importance_channel', // تأكد إنك عامل القناة دي في Flutter
                    clickAction: 'FLUTTER_NOTIFICATION_CLICK',
                },
            },
            data: {
                order_id: orderId,
                notification_type: 'new_assigned_order' // عشان التطبيق يعرف يفتح صفحة إيه
            }
        };
    
        try {
            await admin.messaging().send(message);
            return { success: true };
        } catch (error) {
            throw new functions.https.HttpsError('internal', 'فشل إرسال الإشعار');
        }
    });
    // دالة لحساب المستحقات أوتوماتيك عند أي تحديث لرصيد المدير
exports.updateManagerDues = functions.firestore
    .document('managers/{managerId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        // لو رصيد الأرباح اتغير
        if (newData.totalEarnings !== oldData.totalEarnings) {
            const commissionRate = newData.commissionRate || 0; // نسبة عمولتك أنت
            const calculatedDues = newData.totalEarnings * commissionRate;

            // تحديث قيمة المستحقات أوتوماتيك في قاعدة البيانات
            return change.after.ref.update({
                calculatedDues: calculatedDues
            });
        }
        return null;
    });
    const bcrypt = require('bcryptjs');
 