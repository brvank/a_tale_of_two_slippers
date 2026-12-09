# Google Play Store Listing Details — A Tale of Two Slippers

Use the copy-paste fields, store settings, and graphic assets below when creating your store listing in **Google Play Console**.

---

## 1. Main Store Listing Text

### App Name (22 / 30 characters)
```text
A Tale of Two Slippers
```

### Short Description (75 / 80 characters)
```text
Read your magical slipper's clues to find the passing car holding its twin!
```

### Full Description (2,397 / 4,000 characters)
```text
Your cozy pair of slippers share a secret: they are linked by quantum entanglement! One morning, your Right Slipper slipped out the door and ended up inside a moving car somewhere on the city streets. Grab your cardboard box, watch your Left Slipper react in real time, and flag the exact car carrying its missing twin!

READ LIVE QUANTUM CLUES
Because both slippers are quantum-entangled, whatever happens to the missing slipper in traffic happens to the slipper in your box:
• Compass-Lock Turning: Your Left Slipper always faces the exact direction the target car is driving.
• Speed, Braking & Cornering: Watch it pitch, roll, and slide as the car accelerates or brakes at traffic lights.
• Speed Bump Hops: Spot sudden hops whenever the suspect car rolls over a yellow speed bump.
• Road Surface Vibrations & Sounds: Distinct vibrations and audio clues reveal Asphalt, Cobblestone strips, Metal Bridges, and Gravel roads.
• Water Puddles & Tunnels: Blue splash droplets mean the car just hit a puddle; a dimming cyan glow means it entered a dark tunnel.
• Slipper Swaps: On tougher rounds, watch for a bright pink flash—the missing slipper just hopped into a nearby car!

USE YOUR DETECTIVE TOOLS
• Inspect Box: Zoom in closely on your cardboard box to catch subtle tilts, shakes, and turns.
• Shake Box Pulse: Trigger a quantum pulse—if the target car is within range, its hazard lights blink and it wiggles (and honks in Cozy mode!).
• Traffic Cone & Crosswalks: Drop your traffic cone to hold a lane for 10 seconds, or press crosswalk buttons to turn traffic lights red and inspect lookalike cars up close.
• Flag the Car: Aim at the suspect car and flag it before you run out of your 3 Traffic Permits!

MODES, LEVELS & DIFFICULTIES
• 3 Vibrant 3D Neighborhoods: Explore Sunny Suburb Loop, Cobblestone Market, and Rush Hour Downtown.
• Shift Mode & Endless Arcade: Complete 3-round shifts for star ratings and bonuses, or test your speed against the clock in Endless mode.
• 3 Difficulty Presets: Play at your own pace in Cozy, challenge your observation in Detective, or brace for fast traffic in Rush Hour.
• Kid-Friendly & Fair: Features a narrated 3D intro story, cozy procedural music, responsive touch controls, 3 regenerating lives (1 free life every 5 minutes), and optional rewarded ads to restore lives immediately.

Can you reunite the two slippers before rush hour takes over?
```

---

## 2. Store Settings & Contact Details

- **App or Game:** Game
- **Free or Paid:** Free
- **Package Name:** `com.studio.arcabh.a_tale_of_two_slippers`
- **Suggested Primary Category:** Puzzle (or Casual)
- **Suggested Tags (up to 5):** `Puzzle`, `Casual`, `Detective`, `Single player`, `Stylized`
- **Developer Contact Email:** `mauryaankit482@gmail.com`
- **Privacy Policy File:** [PRIVACY_POLICY.md](../PRIVACY_POLICY.md)
  - *Note:* Google Play requires a publicly accessible `https://` URL for your Privacy Policy (for example, by hosting `PRIVACY_POLICY.md` via GitHub Pages or linking to a hosted webpage).

---

## 3. App Content Declarations (Google Play Console)

### Ads
- **Contains ads?** **Yes** — The app uses Google AdMob (`ca-app-pub-8757366923362108~8628351820`) for optional Rewarded Ads (`+3 Lives`) and Google UMP for consent management.
- **In-app purchases?** **No**

### Target Audience & Content
- **Target Age Group:** Family- / Kid-friendly puzzle game. Note that AdMob requests are explicitly configured with `MAX_AD_CONTENT_RATING_G` (General Audiences). If you select children under 13 in your Target Audience, ensure your AdMob dashboard settings also comply with Google Play's Families Ads Program requirements.
- **Content Rating (IARC Questionnaire):**
  - No violence, blood, sexual content, profanity, gambling, or user-to-user chat/UGC.

### Data Safety Summary (Matches `PRIVACY_POLICY.md`)
- **Does your app collect or share any of the required user data types?** **Yes** (due to third-party Google Mobile Ads / AdMob SDK; the developer does not operate backend servers or collect user data directly).
- **Data collected by third-party SDK (Google Mobile Ads / AdMob):**
  - **App activity** (App interactions / ad interactions) — Advertising or marketing, Analytics, Fraud prevention
  - **Device or other IDs** (Android Advertising ID / `AD_ID`) — Advertising or marketing, Analytics, Fraud prevention
  - **App info and performance** (Crash logs / diagnostics) — Analytics, App functionality
  - **Location (Approximate location, derived from IP address by AdMob)** — Advertising or marketing
- **Is all data encrypted in transit?** **Yes** (Google Mobile Ads SDK uses HTTPS/TLS).
- **Can users request data deletion?** Users can reset/delete their Advertising ID in Android Settings and delete local save data by clearing app storage or uninstalling.

---

## 4. Play Store Graphic Assets (`playstore/`)

All required graphics have been generated and sized to Google Play Console specifications:

| Asset Type | Location / File | Dimensions | Format & Size | Play Console Spec |
|---|---|---|---|---|
| **App Icon** | `playstore/app_icon_512x512.png` | `512 × 512 px` | 32-bit PNG (443.5 KB) | 512 × 512 px, 32-bit PNG, max 1024 KB |
| **Feature Graphic** | `playstore/feature_graphic_1024x500.png` | `1024 × 500 px` | PNG (1.16 MB) | 1024 × 500 px, JPEG or 24-bit PNG, max 15 MB |
| **Phone Screenshots (5)** | `playstore/phone/*.png` | `1920 × 1080 px` (16:9) | PNG (2.22–2.92 MB each) | 2–8 screenshots, 16:9, each side 320–3,840 px, max 8 MB |
| **7-Inch Tablet Screenshots (5)** | `playstore/tablet_7inch/*.png` | `1920 × 1080 px` (16:9) | PNG (2.22–2.92 MB each) | Up to 8 screenshots, 16:9, each side 320–3,840 px, max 8 MB |
| **10-Inch Tablet Screenshots (5)** | `playstore/tablet_10inch/*.png` | `2560 × 1440 px` (16:9) | PNG (3.46–4.69 MB each) | Up to 8 screenshots, 16:9, each side 1,080–7,680 px, max 8 MB |

Each screenshot folder contains 5 scenes modeled closely after the actual Godot 4 low-poly 3D game visuals and HUD:
1. `01_sunny_suburb_*` — Level 1: Sunny Suburb Loop (first-person cardboard box, glowing slipper, speed bump, cobblestone patch, mobile HUD)
2. `02_cobblestone_market_*` — Level 2: Cobblestone Market (traffic cone stopping cars, crosswalk light, canal bridge, touch controls)
3. `03_rush_hour_downtown_*` — Level 3: Rush Hour Downtown (sunset sky-overpass vantage, Inspect Box close-up, tunnel & traffic)
4. `04_story_cutscene_*` — Opening Story Cutscene (quantum-entangled pair of slippers on tabletop rug)
5. `05_main_menu_*` — Main Menu (difficulty presets, level stars, lives & rewarded ad button, Endless mode)
