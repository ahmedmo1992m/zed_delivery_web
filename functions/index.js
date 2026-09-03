const functions = require('firebase-functions/v1');
const { onCall } = require("firebase-functions/v2/https");
const { onDocumentUpdated } = require("firebase-functions/v2/firestore");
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

// --- 2. دالة الشات الذكي مع العملاء (zedChat) ---
exports.zedChat = onCall({ region: "us-central1", memory: "1GiB" }, async (request) => {
    try {
        const { userId, message, sessionId, images, audio, deviceId, lat, lng } = request.data;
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

        // 🛡️ بوابة الأمان: التعامل مع الأوردرات المكتملة أو الملغية أو المقبولة
        const sessionRef = admin.firestore()
            .collection('conversations').doc(userId)
            .collection('user_sessions').doc(sessionId);
        
        const sessionDoc = await sessionRef.get();
        
        if (sessionDoc.exists) {
            const sessionData = sessionDoc.data();

            // التعامل مع الأوردرات المكتملة أو الملغية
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

            // لو الأوردر لسه مع المندوب (Accepted)
            if (sessionData.isOrderFinalized === true) {
                await sessionRef.update({
                    messages: admin.firestore.FieldValue.arrayUnion({
                        role: 'user',
                        content: message || "",
                        timestamp: new Date()
                    }),
                    lastUpdate: admin.firestore.FieldValue.serverTimestamp()
                });
                return { status: "success", response: "" }; 
            }
        }

        // --- جلب المدن ديناميكياً من Firestore وفحص النطاق ---
        let cityKey = null;
        let activeSystemPrompt = null;

        if (lat && lng) {
            const locationsSnap = await admin.firestore().collection('locations_config').get();
            
            for (const doc of locationsSnap.docs) {
                const cityData = doc.data();
                const distance = getDistance(lat, lng, cityData.lat, cityData.lng);
                const allowedRadiusKm = cityData.radius / 1000; 

                if (distance <= allowedRadiusKm) {
                    cityKey = doc.id;
                    activeSystemPrompt = cityData.systemPrompt;
                    break;
                }
            }
        }

        if (!cityKey) {
            const outOfRangeMsg = "عفواً، بِـنْجـز لا يغطي منطقتك . نحن نخدم المنصورة، والقرى المجاورة فقط حالياً ...";
            
            await sessionRef.set({
                sessionId: sessionId,
                deviceId: deviceId || "unknown",
                lastUpdate: admin.firestore.FieldValue.serverTimestamp(),
                messages: admin.firestore.FieldValue.arrayUnion(
                    { 
                        role: 'user', 
                        content: message || "طلب جديد", 
                        timestamp: new Date() 
                    },
                    { 
                        role: 'model', 
                        content: outOfRangeMsg, 
                        timestamp: new Date() 
                    }
                )
            }, { merge: true });

            return { 
                status: "success", 
                response: outOfRangeMsg 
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
        } else {
            let history = (sessionDoc.exists && sessionDoc.data().messages) ? sessionDoc.data().messages.slice(-10) : [];
            let formattedHistory = history.map(msg => ({ role: msg.role === 'user' ? 'user' : 'model', parts: [{ text: msg.content || " " }] }));
            
            const chat = model.startChat({ history: formattedHistory, generationConfig });

            if (audio && audio.length > 0) {
                const audioPart = { inlineData: { data: audio, mimeType: "audio/m4a" } };
                const result = await chat.sendMessage([message || "اسمع الطلب ده", audioPart]);
                responseText = result.response.text();
            } else {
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
                        }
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
                    content: message ? message : (audio ? "رسالة صوتية 🎙️✨" : (images && images.length > 0 ? "🖼️ صور" : "طلب جديد")), 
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

// --- 3. إشعار العميل عند قبول الطلب ---
exports.onOrderAccepted = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const prevData = change.before.data();

        if (prevData.status === 'pending' && newData.status === 'accepted') {
            const { clientId, sessionId, agentName, agentPhone } = newData;

            if (clientId && sessionId && agentName) {
                const autoReply = `🚨 تواصل مع المندوب: [${agentName}] استلم أوردرك. رقم التواصل: ${agentPhone}`;
                try {
                    const userDoc = await admin.firestore().collection('users').doc(clientId).get();
                    const fcmToken = userDoc.data()?.fcmToken;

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
                                    sound: 'notification',
                                    channelId: 'high_importance_channel'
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
                    isOrderFinalized: true,
                    status: 'accepted',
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

// --- 4. تحديث حالة المندوب (Online / Offline) ---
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

// --- 5. إشعار للمناديب عند إنشاء طلب جديد ---
exports.sendNewOrderNotification = functions.firestore
    .document('{collectionId}/{orderId}')
    .onCreate(async (snap, context) => {
        const { collectionId, orderId } = context.params;
        if (collectionId !== 'client_orders' && collectionId !== 'orders') return null;

        try {
            const newOrder = snap.data();
            
            // بناء الاستعلام الأساسي: جلب كل المناديب المتصلين (isOnline)
            let query = admin.firestore()
                .collection('agents')
                .where('isOnline', '==', true);

            // إن وجد manager_id نفلتر المناديب التابعين له، وإلا سيتم إرسال الإشعار لجميع المناديب المتصلين
            if (newOrder.manager_id) {
                query = query.where('manager_id', '==', newOrder.manager_id);
            }

            const onlineAgents = await query.get();

            const agentTokens = [];
            onlineAgents.forEach(doc => {
                const token = doc.data()?.fcmToken;
                if (token) agentTokens.push(token);
            });

            if (agentTokens.length > 0) {
                const payload = {
                    tokens: agentTokens,
                    notification: {
                        title: '🔔 أبشر يابطل',
                        body: 'أوردر جديد متاح الآن.',
                    },
                    data: { order_id: orderId }
                };
                await admin.messaging().sendEachForMulticast(payload);
            }
        } catch (e) { console.error("Agent Notif Error:", e); }

        return null;
    });

exports.dailyReminderNotification = functions.pubsub.schedule('0 15 * * *')
    .timeZone('Africa/Cairo')
    .onRun(async (context) => {
        try {
            const usersSnapshot = await admin.firestore().collection('users').get();
            const tokens = [];

            usersSnapshot.forEach(userDoc => {
                const userData = userDoc.data();
                const fcmToken = userData?.fcmToken;
                if (fcmToken) tokens.push(fcmToken);
            });

            if (tokens.length === 0) {
                console.log("لا توجد رموز تذكير متاحة للإرسال.");
                return null;
            }

            // تقسيم التوكنز إلى دفعات (كل دفعة 500 كحدقص أقصى لسلامة السيرفر)
            const batchSize = 500;
            let totalSent = 0;

            for (let i = 0; i < tokens.length; i += batchSize) {
                const chunk = tokens.slice(i, i + batchSize);
                
                const payload = {
                    tokens: chunk,
                    notification: {
                        title: ' "طلباتك في الانجاز" ! ⚡🫡',
                        body: 'طلباتك علينا..  جاهزين نوصل لك أي حاجة ! 🛵🤍',
                    },
                    data: { 
                        notification_type: 'marketing_reminder' 
                    },
                    android: {
                        priority: 'normal',
                        notification: {
                            sound: 'default',
                            channelId: 'default_channel'
                        }
                    }
                };

                const response = await admin.messaging().sendEachForMulticast(payload);
                totalSent += response.successCount;
            }

            console.log(`تم إرسال إشعارات التذكير الهادئة بنجاح لـ ${totalSent} مستخدم من أصل ${tokens.length}`);
            return null;
        } catch (error) {
            console.error("Daily Reminder Error:", error);
            return null;
        }
    });

// --- 7. إشعار للعميل عند إرسال المندوب رسالة في الشات ---
exports.onDriverChatMessage = functions.firestore
    .document('conversations/{clientId}/user_sessions/{sessionId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        if (!newData.messages || newData.messages.length <= (oldData.messages ? oldData.messages.length : 0)) {
            return null;
        }

        const lastMessage = newData.messages[newData.messages.length - 1];

        if (lastMessage.role === 'driver') {
            const clientId = context.params.clientId;
            const sessionId = context.params.sessionId;

            try {
                const userDoc = await admin.firestore().collection('users').doc(clientId).get();
                const fcmToken = userDoc.data()?.fcmToken;

                if (fcmToken) {
                    const payload = {
                        notification: {
                            title: `💬 رسالة من المندوب: ${lastMessage.senderName || 'بِـنْجـز'}`,
                            body: lastMessage.content || '',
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
                }
            } catch (err) {
                console.error("Error sending chat notification to client:", err);
            }
        }
        return null;
    });

// --- 8. إشعار للمندوب عند إرسال العميل رسالة في الشات ---
exports.onUserChatMessage = functions.firestore
    .document('conversations/{clientId}/user_sessions/{sessionId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        if (!newData.messages || newData.messages.length <= (oldData.messages ? oldData.messages.length : 0)) {
            return null;
        }

        const lastMessage = newData.messages[newData.messages.length - 1];

        if (lastMessage.role === 'user') {
            const sessionId = context.params.sessionId;

            try {
                const orderQuery = await admin.firestore()
                    .collection('client_orders')
                    .where('sessionId', '==', sessionId)
                    .where('status', '==', 'accepted')
                    .limit(1)
                    .get();

                if (!orderQuery.empty) {
                    const orderData = orderQuery.docs[0].data();
                    const agentId = orderData.assignedAgentPhone || orderData.agentId;

                    if (agentId) {
                        const agentDoc = await admin.firestore().collection('agents').doc(agentId).get();
                        const agentFcmToken = agentDoc.data()?.fcmToken;

                        if (agentFcmToken) {
                            const payload = {
                                notification: {
                                    title: `💬 رسالة من العميل`,
                                    body: lastMessage.content || '',
                                },
                                data: {
                                    notification_type: 'new_chat_message_to_agent',
                                    sessionId: sessionId,
                                    clientId: context.params.clientId
                                },
                                android: {
                                    priority: 'high',
                                    notification: {
                                        sound: 'notification',
                                        channelId: 'high_importance_channel'
                                    }
                                },
                                token: agentFcmToken
                            };
                            await admin.messaging().send(payload);
                        }
                    }
                }
            } catch (err) {
                console.error("Error sending chat notification to agent:", err);
            }
        }
        return null;
    });

// --- 9. إغلاق الشات وإرسال إشعار عند اكتمال الطلب ---
exports.onOrderCompleted = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const prevData = change.before.data();

        if (prevData.status !== 'completed' && newData.status === 'completed') {
const { clientId, sessionId, manager_id } = newData;
const order_price = newData.deliveryPrice || newData.grandTotal || newData.order_price || 0;
            if (manager_id && order_price) {
                const managerRef = admin.firestore().collection('managers').doc(manager_id);
                
                await admin.firestore().runTransaction(async (transaction) => {
                    const managerDoc = await transaction.get(managerRef);
                    if (!managerDoc.exists) return;

                    const currentEarnings = managerDoc.data().totalEarnings || 0;
                    transaction.update(managerRef, {
                        totalEarnings: currentEarnings + parseFloat(order_price)
                    });
                });
            }

            const completionMsg = '✅ تم تسليم طلبك بنجاح . لو في مشكلة كلم خدمة العملاء . المحادثة مغلقة الآن، لعمل طلب جديد استخدم زر الإضافة (+) من أعلى الصفحة وشكرا لاستخدامك بِـنْجـز .';
            try {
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

// --- 10. إغلاق الشات وإرسال إشعار عند إلغاء الطلب ---
exports.onOrderCancelled = functions.firestore
    .document('client_orders/{orderId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        if (oldData.status !== 'canceled' && newData.status === 'canceled') {
            const { clientId, sessionId } = newData;
            const cancellationMsg = '❌ يافندم تم إلغاء طلبك. لو عندك استفسار تقدر تواصل مع الدعم الفني. المحادثة مغلقة الآن، لعمل طلب جديد استخدم زر الإضافة (+) من أعلى الصفحة.';

            try {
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

// --- 11. إرسال إشعار للمندوب المخصص من المدير ---
exports.sendAssignedNotification = functions.https.onCall(async (data, context) => {
    const { agentToken, orderId } = data;

    const message = {
        token: agentToken,
        notification: {
            title: '🚨 أوردر جديد تم إسناده لك!',
            body: 'المدير أسند لك أوردر جديد الآن، افتح التطبيق للتفاصيل.',
        },
        android: {
            priority: 'high',
            notification: {
                sound: 'notification',
                channelId: 'high_importance_channel',
                clickAction: 'FLUTTER_NOTIFICATION_CLICK',
            },
        },
        data: {
            order_id: orderId,
            notification_type: 'new_assigned_order'
        }
    };

    try {
        await admin.messaging().send(message);
        return { success: true };
    } catch (error) {
        throw new functions.https.HttpsError('internal', 'فشل إرسال الإشعار');
    }
});

// --- 12. حساب مستحقات المدير تلقائياً عند تغيير الأرباح ---
exports.updateManagerDues = functions.firestore
    .document('managers/{managerId}')
    .onUpdate(async (change, context) => {
        const newData = change.after.data();
        const oldData = change.before.data();

        if (newData.totalEarnings !== oldData.totalEarnings) {
            const commissionRate = newData.commissionRate || 0;
            const calculatedDues = (newData.totalEarnings || 0) * commissionRate;

            // حماية لمنع التكرار اللانهائي للاستدعاء
            if (newData.calculatedDues !== calculatedDues) {
                return change.after.ref.update({
                    calculatedDues: calculatedDues
                });
            }
        }
        return null;
    });

// --- 13. إشعار للمدير عند استلام طلب معلق جديد ---
exports.notifyManagerOnNewPendingOrder = functions.firestore
    .document('{collectionId}/{orderId}')
    .onCreate(async (snap, context) => {
        const { collectionId, orderId } = context.params;
        
        if (collectionId !== 'client_orders' && collectionId !== 'orders') return null;

        const orderData = snap.data();
        const status = orderData.status;
        const managerId = orderData.manager_id;

        if (status === 'pending' && managerId) {
            try {
                const managerDoc = await admin.firestore().collection('managers').doc(managerId).get();
                
                if (!managerDoc.exists) return null;

                const managerData = managerDoc.data();
                const fcmToken = managerData.fcmToken;

                if (fcmToken) {
                    const payload = {
                        notification: {
                            title: '🔔 طلب جديد معلق!',
                            body: 'تم استلام طلب جديد يحتاج إلى إسناده لمندوب.',
                        },
                        data: {
                            orderId: orderId,
                            notification_type: 'new_pending_order',
                            collection: collectionId
                        },
                        android: {
                            priority: 'high',
                            notification: {
                                sound: 'notification',
                                channelId: 'high_importance_channel'
                            }
                        },
                        token: fcmToken
                    };

                    await admin.messaging().send(payload);
                }
            } catch (error) {
                console.error("Error sending manager notification:", error);
            }
        }
        return null;
    });

// --- 14. القبول التلقائي للأوردرات لأقرب مندوب للشركة ---
exports.autoAcceptOrder = functions.firestore
    .document('{collectionId}/{orderId}')
    .onCreate(async (snap, context) => {
        const { collectionId, orderId } = context.params;
        if (collectionId !== 'client_orders' && collectionId !== 'orders') return null;

        const orderData = snap.data();
        
        if (orderData.status !== 'pending') return null;
        if (!orderData.manager_id) return null;

        try {
            const db = admin.firestore();
            
            // الاستعلام عن المناديب الأونلاين والذين يفعلون القبول التلقائي والتابعين لفس المدير
            const query = db.collection('agents')
                .where('isOnline', '==', true)
                .where('auto_accept', '==', true)
                .where('manager_id', '==', orderData.manager_id);

            const onlineAgentsSnap = await query.get();
            if (onlineAgentsSnap.empty) return null;

            const availableAgents = [];

            onlineAgentsSnap.forEach(doc => {
                const agentData = doc.data();

                // الفحص باستخدام الحقول الفعلية الموجودة في قاعدة البيانات لديك
                const isNotActive = agentData.isActive === false;
                const isNotAvailable = agentData.isAvailable === false;
                const isOffOrBreak = agentData.status === 'break' || agentData.status === 'off' || agentData.status === 'ended' || agentData.status === 'rest';

                // إضافة المندوب فقط إذا كان حسابه نشط ومتاح وليست حالته استراحة أو أوفلاين
                if (!isNotActive && !isNotAvailable && !isOffOrBreak) {
                    availableAgents.push({ id: doc.id, ...agentData });
                }
            });

            if (availableAgents.length === 0) {
                console.log("لا يوجد مناديب متاحين حالياً للقبول التلقائي.");
                return null;
            }

            // البحث عن أقرب مندوب بناءً على خطوط الطول والعرض (latitude & longitude)
            let nearestAgent = null;
            let minDistance = Infinity;

            const orderLat = orderData.customerLocation?.latitude || orderData.lat;
            const orderLng = orderData.customerLocation?.longitude || orderData.lng;

            availableAgents.forEach(agent => {
                const agentLat = agent.latitude;
                const agentLng = agent.longitude;

                if (orderLat && orderLng && agentLat && agentLng) {
                    const distance = getDistance(orderLat, orderLng, agentLat, agentLng);
                    if (distance < minDistance) {
                        minDistance = distance;
                        nearestAgent = agent;
                    }
                }
            });

            // لو مفيش إحداثيات موقع في الأوردر، نختار أول مندوب متاح في القائمة المفلترة
            if (!nearestAgent && availableAgents.length > 0) {
                nearestAgent = availableAgents[0];
            }

            // إسناد الطلب للمندوب بأسمائه الصحيحة في الفايرستور
            if (nearestAgent) {
                await snap.ref.update({
                    status: 'accepted',
                    agentId: nearestAgent.id,
                    agentName: nearestAgent.agentName || 'مندوب بنجز',
                    agentPhone: nearestAgent.agentPhone || nearestAgent.id,
                    assignedAgentPhone: nearestAgent.agentPhone || nearestAgent.id,
                    autoAcceptedAt: admin.firestore.FieldValue.serverTimestamp()
                });
            }

        } catch (error) {
            console.error("Auto-Accept Error:", error);
        }

        return null;
    });
// --- 15. إشعار للمحل عند وصول طلب جديد ---
exports.notifyStoreOnNewOrder = functions.firestore
    .document('stores/{storeId}/orders/{orderId}')
    .onCreate(async (snap, context) => {
        const { storeId, orderId } = context.params;

        try {
            const storeDoc = await admin.firestore().collection('stores').doc(storeId).get();
            if (!storeDoc.exists) return null;

            const storeData = storeDoc.data();
            const fcmToken = storeData.fcmToken;

            if (fcmToken) {
                const payload = {
                    notification: {
                        title: '🛍️ طلب جديد للمحل!',
                        body: 'وصلك طلب جديد في قائمة الطلبات المطلوبة، افتح التطبيق للتفاصيل.',
                    },
                    data: {
                        storeId: storeId,
                        orderId: orderId,
                        notification_type: 'new_store_order'
                    },
                    android: {
                        priority: 'high',
                        notification: {
                            sound: 'notification',
                            channelId: 'high_importance_channel',
                            priority: 'max'
                        }
                    },
                    token: fcmToken
                };

                await admin.messaging().send(payload);
            }
        } catch (error) {
            console.error("Store Order Notification Error:", error);
        }

        return null;
    });

// --- 16. تحديث مواعيد فتح وإغلاق المحلات أوتوماتيكياً كل 15 دقيقة ---
exports.autoUpdateStoreStatus = functions.pubsub.schedule('every 15 minutes')
    .timeZone('Africa/Cairo')
    .onRun(async (context) => {
        try {
            const now = new Date();
            const cairoTimeString = now.toLocaleTimeString("en-US", {
                timeZone: "Africa/Cairo",
                hour12: false,
                hour: '2-digit',
                minute: '2-digit'
            });

            const [currentHour, currentMinute] = cairoTimeString.split(':').map(Number);
            const currentTotalMinutes = (currentHour * 60) + currentMinute;

            const storesSnap = await admin.firestore().collection('stores').get();
            if (storesSnap.empty) return null;

            const batch = admin.firestore().batch();
            let updatedCount = 0;

            storesSnap.forEach(doc => {
                const storeData = doc.data();

                if (storeData.openTime && storeData.closeTime) {
                    const [openH, openM] = storeData.openTime.split(':').map(Number);
                    const [closeH, closeM] = storeData.closeTime.split(':').map(Number);

                    const openMinutes = (openH * 60) + openM;
                    const closeMinutes = (closeH * 60) + closeM;

                    let shouldBeOpen = false;

                    if (openMinutes < closeMinutes) {
                        shouldBeOpen = (currentTotalMinutes >= openMinutes && currentTotalMinutes < closeMinutes);
                    } else {
                        shouldBeOpen = (currentTotalMinutes >= openMinutes || currentTotalMinutes < closeMinutes);
                    }

                    if (storeData.isOpen !== shouldBeOpen) {
                        batch.update(doc.ref, { isOpen: shouldBeOpen });
                        updatedCount++;
                    }
                }
            });

            if (updatedCount > 0) {
                await batch.commit();
            }

        } catch (error) {
            console.error("خطأ في تحديث مواعيد المحلات التلقائي:", error);
        }
        return null;
    });
// --- 17. إضافة النقاط للعميل عند اكتمال الطلب (الحساب الذكي من السيرفر) ---

//
    // --- 19. تحديث حالة المحل فوراً عند تعديل مواعيد الفتح والإغلاق ---
exports.updateStoreStatusOnWrite = functions.firestore
    .document('stores/{storeId}')
    .onWrite(async (change, context) => {
        if (!change.after.exists) return null; // لو تم حذف المحل

        const storeData = change.after.data();
        const beforeData = change.before.exists ? change.before.data() : null;

        // لو مواعيد الفتح والغلق لم تتغير، لا داعي لإعادة الحساب 
        // (حتى لا يتم إلغاء أي تغيير يدوي يقوم به المدير لزر مفتوح/مغلق بخلاف المواعيد)
        if (beforeData && 
            beforeData.openTime === storeData.openTime && 
            beforeData.closeTime === storeData.closeTime) {
            return null;
        }

        if (storeData.openTime && storeData.closeTime) {
            const now = new Date();
            const cairoTimeString = now.toLocaleTimeString("en-US", {
                timeZone: "Africa/Cairo",
                hour12: false,
                hour: '2-digit',
                minute: '2-digit'
            });

            const [currentHour, currentMinute] = cairoTimeString.split(':').map(Number);
            const currentTotalMinutes = (currentHour * 60) + currentMinute;

            const [openH, openM] = storeData.openTime.split(':').map(Number);
            const [closeH, closeM] = storeData.closeTime.split(':').map(Number);

            const openMinutes = (openH * 60) + openM;
            const closeMinutes = (closeH * 60) + closeM;

            let shouldBeOpen = false;

            if (openMinutes < closeMinutes) {
                shouldBeOpen = (currentTotalMinutes >= openMinutes && currentTotalMinutes < closeMinutes);
            } else {
                shouldBeOpen = (currentTotalMinutes >= openMinutes || currentTotalMinutes < closeMinutes);
            }

            // تحديث حالة المحل فوراً في قاعدة البيانات إذا كانت الحالة الجديدة مختلفة
            if (storeData.isOpen !== shouldBeOpen) {
                await change.after.ref.update({ isOpen: shouldBeOpen });
            }
        }

        return null;
    });
 const db = admin.firestore();
// دالة لحساب المسافة بالخط المستقيم (Haversine formula) بالكيلومتر
function calculateDistanceInKm(lat1, lon1, lat2, lon2) {
  const toRad = (value) => (value * Math.PI) / 180;
  const R = 6371; // نصف قطر الأرض بالكيلومتر
  const dLat = toRad(lat2 - lat1);
  const dLon = toRad(lon2 - lon1);
  const a =
    Math.sin(dLat / 2) * Math.sin(dLat / 2) +
    Math.cos(toRad(lat1)) *
      Math.cos(toRad(lat2)) *
      Math.sin(dLon / 2) *
      Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c;
}

exports.createOrderSecure = onCall(async (request) => {
  // 1. التحقق من تسجيل دخول المستخدم
  if (!request.auth) {
    throw new HttpsError(
      "unauthenticated",
      "يجب تسجيل الدخول لتنفيذ هذه العملية."
    );
  }

  const userId = request.auth.uid;
  const data = request.data;

  const {
    storeId,
    items,
    customerLocation,
    storeLocation,
    usePoints,
    paymentMethod,
    vodafoneCashNumber,
    couponCode,
    profitPercentage,
    storeName,
    storeAddress,
    storeRegion,
    storePhone,
    userData,
  } = data;

  if (!storeId || !items || !items.length || !customerLocation || !storeLocation) {
    throw new HttpsError(
      "invalid-argument",
      "بيانات الطلب غير مكتملة."
    );
  }

  try {
    // 2. جلب إعدادات التوصيل ديناميكياً من Firestore (مجموعة settings -> مستند delivery_config)
    let baseFee = 20.0;
    let baseKm = 1.0;
    let extraKmRate = 5.0;

    const configDoc = await db.collection("settings").doc("delivery_config").get();
    if (configDoc.exists) {
      const configData = configDoc.data();
      baseFee = Number(configData.baseFee ?? 20.0);
      baseKm = Number(configData.baseKm ?? 1.0);
      extraKmRate = Number(configData.extraKmRate ?? 3.0);
    }
let pointsRatio = 1.0;
    const appConfigDoc = await db.collection("settings").doc("app_config").get();
    if (appConfigDoc.exists && appConfigDoc.data().points_ratio !== undefined) {
      pointsRatio = Number(appConfigDoc.data().points_ratio);
    }
    // 3. حساب المسافة ورسوم التوصيل في السيرفر للأمان
    const distanceInKm = calculateDistanceInKm(
      storeLocation.latitude,
      storeLocation.longitude,
      customerLocation.latitude,
      customerLocation.longitude
    );

    let deliveryFee = 0;
    let remainingDistance = distanceInKm;

    if (remainingDistance > 0) {
      deliveryFee += baseFee;
      remainingDistance -= baseKm;
    }

    if (remainingDistance > 0) {
      deliveryFee += Math.ceil(remainingDistance) * extraKmRate;
    }

    // 4. حساب إجمالي المنتجات
    let productsTotal = 0;
    items.forEach((item) => {
      const price = Number(item.priceOriginal || item.price || 0);
      const qty = Number(item.quantity || 1);
      productsTotal += price * qty;
    });

    // 5. حساب النقاط
    let pointsDiscount = 0;
    let clientPoints = 0;
    const clientRef = db.collection("clients").doc(userId);
    const clientDoc = await clientRef.get();

    if (clientDoc.exists) {
      clientPoints = Number(clientDoc.data().points || 0);
    }

    if (usePoints && clientPoints > 0) {
      pointsDiscount = clientPoints;
      if (pointsDiscount > productsTotal) {
        pointsDiscount = productsTotal;
      }
    }

    // 6. التحقق من الكوبون (إن وجد)
   // ✅ حط الكود الجديد ده مكانه بالكامل:
let couponDiscount = 0;
if (couponCode) {
  const couponDoc = await db.collection("coupons").doc(couponCode).get();
  if (couponDoc.exists) {
    const couponData = couponDoc.data();
    const usedBy = couponData.usedBy || [];
    const now = admin.firestore.Timestamp.now();
    const expiry = couponData.expiry; // تاريخ الانتهاء
    const maxUses = Number(couponData.maxUses || 0); // الحد الأقصى للاستخدام

    const isNotUsed = !usedBy.includes(userId);
    const isNotExpired = !expiry || expiry.toMillis() > now.toMillis();
    const hasRemainingUses = maxUses === 0 || usedBy.length < maxUses;
    const meetsMinAmount = productsTotal >= Number(couponData.minOrderAmount || 0);

    // يتم تطبيق الخصم فقط إذا تحققت كافة الشروط
    if (isNotUsed && isNotExpired && hasRemainingUses && meetsMinAmount) {
      couponDiscount = Number(couponData.discount || 0);
    }
  }
}

    // 7. الإجمالي النهائي
   const finalTotal = productsTotal - pointsDiscount - couponDiscount + deliveryFee;

// ✅ حط السطر الجديد ده مكانه:
const earnedPoints = (usePoints || pointsRatio <= 0) 
  ? 0 
  : Math.floor((productsTotal / 100) * pointsRatio);

const orderRefMain = db.collection("orders").doc();
    const orderId = orderRefMain.id;
    
    const orderRefStore = db.collection("stores").doc(storeId).collection("orders").doc(orderId);

    // توليد رقم تسلسلي تصاعدي للطلب
    const counterRef = db.collection("metadata").doc("order_counter");
    let orderNumber = 144;
    await db.runTransaction(async (transaction) => {
      const counterDoc = await transaction.get(counterRef);
      if (counterDoc.exists) {
        orderNumber = Number(counterDoc.data().current || counterDoc.data().lastNumber || 143) + 1;
      }
      transaction.set(counterRef, { current: orderNumber, lastNumber: orderNumber }, { merge: true });
    });

    const orderData = {
      orderId: orderId,
      clientId: userId,
      customer_id: userId,
      storeId: storeId,
      store_id: storeId, // 👈 إضافة متوافقة مع الداشبورد القديمة والشاشات السابقة
      manager_id: "pnges",
      storeName: storeName || "",
      storeAddress: storeAddress || "",
      storeRegion: storeRegion || "",
      storePhone: storePhone || "",
      customerName: userData?.name || "",     // 👈 اسم العميل
      customerPhone: userData?.phone || "",   // 👈 تليفون العميل
      customerAddress: userData?.address || "",
      customerNotes: userData?.notes || "",
      items: items,
      
      // الحقول المزدوجة للأسعار لضمان قراءتها بشكل متوافق
      productsTotal: productsTotal,
      totalItemsPrice: productsTotal, // 👈 الاسم القديم للأسعار
      subtotal: productsTotal,        // 👈 اسم إضافي احتياطي
      
      deliveryFee: deliveryFee,
      pointsDiscount: pointsDiscount,
      usedPoints: pointsDiscount,
     earnedPoints: earnedPoints,  
     couponDiscount: couponDiscount,
      couponCode: couponCode || null,
      usedCoupon: couponCode || null,
      
      finalTotal: finalTotal,
      grandTotal: finalTotal,         // 👈 الاسم القديم للإجمالي الكلي
      totalStorePayout: productsTotal / (1 + Number(profitPercentage || 0)), // 👈 إجمالي حساب المتجر
      
      paymentMethod: paymentMethod || "cash",
      vodafoneCashNumber: vodafoneCashNumber || null,
      customerLocation: new admin.firestore.GeoPoint(
        customerLocation.latitude,
        customerLocation.longitude
      ),
      storeLocation: new admin.firestore.GeoPoint(
        storeLocation.latitude,
        storeLocation.longitude
      ),
      userData: userData,
      profitPercentage: Number(profitPercentage || 0),
      orderNumber: orderNumber,
      status: "pending",
      timestamp: admin.firestore.FieldValue.serverTimestamp(), // 👈 التاريخ القديم
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    };

    // حفظ الطلب في المكانين في نفس الوقت
    await Promise.all([
      orderRefMain.set(orderData),
      orderRefStore.set(orderData)
    ]);

    // 9. خصم النقاط من العميل لو تم استخدامها
    if (usePoints && pointsDiscount > 0) {
      const remainingPoints = clientPoints - pointsDiscount;
      await clientRef.update({
        points: remainingPoints < 0 ? 0 : remainingPoints,
      });
    }

    // 10. تسجيل استخدام الكوبون لو موجود وتعديل قائمة usedBy
    if (couponCode && couponDiscount > 0) {
      await db.collection("coupons").doc(couponCode).update({
        usedBy: admin.firestore.FieldValue.arrayUnion(userId),
      });
    }

    return {
      success: true,
      orderId: orderId,
      finalTotal: finalTotal,
    };
  } catch (error) {
    console.error("Error creating order securely: ", error);
    throw new HttpsError("internal", error.message);
  }
});

exports.onOrderCompletedAddPoints = onDocumentUpdated("orders/{orderId}", async (event) => {
  const beforeData = event.data.before ? event.data.before.data() : null;
  const afterData = event.data.after ? event.data.after.data() : null;

  if (!beforeData || !afterData) return null;

  const orderId = event.params.orderId;
  const oldStatus = beforeData.status;
  const newStatus = afterData.status;

  // التحقق من تحول حالة الطلب إلى completed
  if (oldStatus !== newStatus && newStatus === "completed") {
    const clientId = afterData.customer_id || afterData.clientId;

    if (!clientId) {
      console.log(`الطلب ${orderId} لا يحتوي على معرف عميل.`);
      return null;
    }

    try {
    // قراءة النقاط المستحقة المسجلة بالفاتورة مباشرة
      let earnedPoints = Number(afterData.earnedPoints || 0);

      if (earnedPoints <= 0) {
        console.log(`لا توجد نقاط مستحقة للطلب ${orderId}.`);
        return null;
      }

      // 4. تحديث رصيد النقاط في مستند العميل داخل مجموعة clients
      const clientRef = db.collection("clients").doc(clientId);

      await db.runTransaction(async (transaction) => {
        const clientDoc = await transaction.get(clientRef);
        
        let currentPoints = 0;
        if (clientDoc.exists && clientDoc.data().points) {
          currentPoints = Number(clientDoc.data().points);
        }

        const newTotalPoints = currentPoints + earnedPoints;

        transaction.set(
          clientRef,
          {
            points: newTotalPoints,
            lastPointsUpdated: admin.firestore.FieldValue.serverTimestamp(),
          },
          { merge: true }
        );
      });

      console.log(`تم بنجاح إضافة ${earnedPoints} نقطة للعميل ${clientId} بناءً على الطلب ${orderId}.`);
    } catch (error) {
      console.error(`خطأ أثناء إضافة النقاط للطلب ${orderId}:`, error);
    }
  }

  return null;
});

