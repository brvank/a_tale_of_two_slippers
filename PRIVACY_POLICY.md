# Privacy Policy for A Tale of Two Slippers

**Effective Date:** December 9, 2026  
**Last Updated:** December 9, 2026  
**Application Name:** A Tale of Two Slippers  
**Package Name:** `com.studio.arcabh.a_tale_of_two_slippers`  
**Developer:** Ankit Kumar Maurya  
**Contact Email:** mauryaankit482@gmail.com  

---

## 1. Introduction

This Privacy Policy describes how **A Tale of Two Slippers** ("the Game", "we", "our", or "us") handles information when you download, install, and play our mobile application on Android or other supported platforms.

We respect your privacy and are committed to transparency. We do **not** require account creation, we do **not** operate custom backend servers, and we do **not** directly collect, store, or sell your personal information. However, the Game uses **Google Mobile Ads (AdMob)** and **Google User Messaging Platform (UMP)** to serve optional rewarded video advertisements and manage regional ad consent.

---

## 2. Information We Collect Directly

We do **not** directly collect any personally identifiable information (such as your name, email address, phone number, physical address, or payment details).

### Local Game Data (Stored Only on Your Device)
To provide core gameplay functionality, the Game saves non-personal progress and preference data locally on your device (`user://save_data.cfg`):
- **Game Preferences:** Whether to show the intro story on launch, whether the intro story has been viewed, and whether on-screen touch controls are enabled.
- **Gameplay Progress & Scores:** Best scores, star ratings, and solved case counts across Shift levels and Endless mode.
- **Lives System State:** Current remaining lives and a local timestamp used solely to calculate life regeneration over time.

This data stays strictly on your device. Android system cloud backup for app data is disabled (`allowBackup="false"`), and this local data is never transmitted to us. You can delete all locally saved data at any time by clearing the app's storage in your device settings or uninstalling the Game.

### Device Text-to-Speech (TTS)
The opening story cutscene uses your device's built-in operating system Text-to-Speech engine to read story narration aloud locally. No audio is recorded, stored, or transmitted.

---

## 3. Third-Party Services & Advertising (Google AdMob)

The Android version of the Game integrates **Google Mobile Ads (AdMob)** (via the Poing Studios Godot AdMob plugin) and **Google User Messaging Platform (UMP)** to offer optional **Rewarded Ads** (for example, choosing to watch an ad to replenish in-game lives).

We configure AdMob ad requests with a maximum ad content rating of **G (General Audiences)**.

When you use the Game, Google and its advertising partners may automatically collect and process certain device and usage information to deliver, personalize (where permitted by your consent/settings), measure, and secure advertisements. Depending on your region, device settings, and consent choices, this may include:
- **Advertising Identifiers:** Such as the Android Advertising ID (`AD_ID`).
- **Device & Network Information:** Device model, operating system version, screen size, language settings, IP address (which may be used to estimate general/approximate location such as country or city), and network connection status.
- **Ad Interaction & Diagnostic Data:** Information about ads viewed, ad clicks, crash logs, and performance diagnostics related to ad delivery.

### Consent Management (UMP)
In regions where user consent is legally required (such as the European Economic Area, the UK, and Switzerland), the Game presents a consent form powered by Google's User Messaging Platform (UMP) before initializing ads, allowing you to manage your ad privacy preferences.

For more information on how Google collects and processes data, please review Google's policies:
- [Google Privacy Policy](https://policies.google.com/privacy)
- [How Google uses information from sites or apps that use our services](https://policies.google.com/technologies/partner-sites)

---

## 4. App Permissions

Based on the Game's configuration and integrated Google Mobile Ads / AndroidX libraries, the Android release package includes the following permissions:
- `INTERNET` and `ACCESS_NETWORK_STATE`: Required to check network availability, display the UMP consent form, and load/show rewarded ads via Google AdMob.
- `AD_ID` / `com.google.android.gms.permission.AD_ID`: Used by Google Mobile Ads SDK for advertising and frequency capping, subject to your consent and OS privacy settings.
- `READ_BASIC_PHONE_STATE`: Included by the Google Mobile Ads / Play Services SDK dependencies.
- `WAKE_LOCK` and `FOREGROUND_SERVICE`: Included by underlying AndroidX WorkManager / Google Mobile Ads background scheduling dependencies.

The Game does **not** request access to your precise GPS location, camera, microphone, contacts, call logs, SMS, or external files/photos.

---

## 5. Children's Privacy

**A Tale of Two Slippers** is designed to be a family- and kid-friendly game, and ad content is restricted to a **G (General Audiences)** rating. We do not knowingly collect personal information directly from children under 13 (or the applicable age of digital consent in your jurisdiction).

Parents and guardians can control ad personalization on Android through **Settings > Google > Ads** (to reset or delete the Advertising ID) or through the consent prompt where available. If you believe that a child has provided personal information to us, or if you have questions regarding children's privacy, please contact us at **mauryaankit482@gmail.com** so we can address your concerns promptly.

---

## 6. Your Privacy Choices & Rights

Depending on your location (including under the **GDPR** in Europe/UK or **CCPA/CPRA** in California), you may have rights regarding data processed by third-party advertising providers, including the right to withdraw consent, opt out of personalized advertising, or request deletion of data held by those providers.

You can exercise control over your data by:
1. **Opting Out of Personalized Ads:** Adjust your Android device's ad settings (**Settings > Privacy / Google > Ads > Delete advertising ID** or **Opt out of Ads Personalization**).
2. **Managing Consent:** Use the UMP consent dialog when presented in applicable regions.
3. **Deleting Local Game Data:** Clear the app's data/cache in your device settings or uninstall the Game.

---

## 7. Data Security

Because we do not collect or store personal data on our own servers, there is no developer-hosted database of user profiles. Local game preferences and progress are stored within the app's private sandboxed storage on your device. Data transmitted by the Google Mobile Ads SDK is encrypted in transit using HTTPS/TLS by Google.

---

## 8. Changes to This Privacy Policy

We may update this Privacy Policy from time to time to reflect changes in our app features, third-party SDKs, or legal requirements. Any updates will be posted in this document with an updated "Last Updated" date. Continued use of the Game after changes are posted constitutes your acceptance of the updated policy.

---

## 9. Contact Us

If you have any questions, requests, or concerns about this Privacy Policy or the Game's privacy practices, please contact:

- **Developer:** Ankit Kumar Maurya
- **Email:** mauryaankit482@gmail.com
- **Project Repository:** https://github.com/brvank/a_tale_of_two_slippers
