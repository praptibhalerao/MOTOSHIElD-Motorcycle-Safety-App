
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();

const db = getFirestore();

exports.notifyEmergencyContacts = onDocumentCreated(
  "riders/{riderId}/alerts/{alertId}",
  async (event) => {
    try {
      const alert = event.data?.data();

      if (!alert) {
        console.log("No alert data found.");
        return;
      }

      const riderId = event.params.riderId;

      // Get rider information
      const riderDoc = await db
        .collection("riders")
        .doc(riderId)
        .get();

      const riderName = riderDoc.data()?.name || "A rider";

      // Get emergency contacts
      const contactsSnapshot = await db
        .collection("riders")
        .doc(riderId)
        .collection("contacts")
        .get();

      const tokens = [];

      for (const contactDoc of contactsSnapshot.docs) {
        const contact = contactDoc.data();
        const linkedUid = contact.linkedUid;

        if (!linkedUid) continue;

        // Get linked contact's FCM token
        const linkedUserDoc = await db
          .collection("riders")
          .doc(linkedUid)
          .get();

        const token = linkedUserDoc.data()?.fcmToken;

        if (token) {
          tokens.push(token);
        }
      }

      // Remove duplicate tokens
      const uniqueTokens = [...new Set(tokens)];

      if (uniqueTokens.length === 0) {
        console.log("No emergency contact FCM tokens found.");
        return;
      }

      const latitude = alert.lat;
      const longitude = alert.lng;

      const mapLink =
        latitude != null && longitude != null
          ? `https://www.openstreetmap.org/?mlat=${latitude}&mlon=${longitude}#map=17/${latitude}/${longitude}`
          : "Location unavailable";

      const message = {
        notification: {
          title: "MOTOSHIELD Emergency Alert",
          body: `${riderName} may need emergency assistance.`,
        },
        data: {
          riderId: String(riderId),
          alertId: String(event.params.alertId),
          latitude: String(latitude ?? ""),
          longitude: String(longitude ?? ""),
          mapLink: String(mapLink),
        },
      };

      // FCM allows up to 500 tokens per multicast request
      for (let i = 0; i < uniqueTokens.length; i += 500) {
        const tokenBatch = uniqueTokens.slice(i, i + 500);

        const response = await getMessaging().sendEachForMulticast({
          ...message,
          tokens: tokenBatch,
        });

        console.log(
          `Notifications sent: ${response.successCount}, failed: ${response.failureCount}`
        );
      }

      console.log("Emergency notifications processed successfully.");
    } catch (error) {
      console.error("Error sending emergency notifications:", error);
    }
  }
);
