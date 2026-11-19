# Grazia Stones — App Store submission pack (iOS 1.0)

App Store Connect app id 6836675126 · bundle `com.graziastones.graziaStones` · team 6Y7BBRW5QF · iPhone only · India only · free (no IAP in 1.0).
Code changes for review are on branch `appstore-prep`. Nothing here is submitted; submission waits for Raghav's written go.

## 1. Metadata (English U.S.)

| Field | Value | Limit |
|---|---|---|
| Name | Grazia Stones | 30 |
| Subtitle | Stone wall designs in AR & AI | 30 |
| Category | Primary: Lifestyle · Secondary: Shopping | |
| Keywords | marble,granite,stone,cladding,wall,tiles,AR,interior,home,design,visualizer,slab,quote,flooring | 100 |
| Support URL | https://grazia-stones.vercel.app | |
| Privacy Policy URL | https://grazia-stones.vercel.app/privacy | |
| Marketing URL | (leave empty) | |
| Copyright | 2026 Grazia Stones | |

**Promotional text (170):**
See natural stone on your own walls before you buy. Place designs in Live AR, try them in a room photo with AI, and get a quote from Grazia Stones.

**Description:**
Grazia Stones brings our natural stone and wall cladding collection to your phone, so you can see a design on your own walls before you order.

LIVE AR ON YOUR WALLS
Point your iPhone at a wall and place a stone design on it at real scale. On iPhones with LiDAR the stone follows the wall and stays behind furniture; other iPhones use plane detection.

MEASURE AND PLAN
Measure a wall with AR, then use the wall calculator to estimate the area and the slabs you need.

AI ROOM STUDIO
Pick a room photo and a design, and AI Room Studio creates a preview of the room with that stone. Previews are a guide: colour, veining and scale are approximate, so see a real sample before you order. You choose whether your photo is shared with the AI service.

AARNA, YOUR STONE ASSISTANT
Ask Aarna about finishes, care, rooms and budgets, and get matching designs from the catalogue.

BROWSE AND ORDER
- Explore collections with sizes, finishes and specifications
- Save favourites to your wishlist
- Request samples and quotes for your project
- Place orders and pay on site after verification (no payment is taken in the app)

Sign in with Apple, Google or email. You can delete your account and its data at any time from Profile or Settings.

Grazia Stones · Kalpi Road, Fazalganj, Kanpur, Uttar Pradesh, India · contactgraziastones@gmail.com

(No "best", no competitor names, no claims about features the app does not have.)

## 2. App Review information

- Sign-in required: Yes (browsing works without an account; AI features, quotes, orders need one)
- Demo account: `ragsproai+grazia-review@gmail.com`
  Password is in the Mac Keychain only. Copy it with:
  `security find-generic-password -s grazia-appreview -a ragsproai+grazia-review@gmail.com -w | pbcopy`
- Contact: Raghav Shah · raghav@ragspro.com · phone: **(Raghav to add)**

**Review notes (paste as is):**
```
Thank you for reviewing Grazia Stones, the official app of Grazia Stones (natural stone and wall cladding, Kanpur, India).

DEMO ACCOUNT
Use the demo account above (Profile > Sign in > Email). You can also browse the catalogue without signing in. Sign in with Apple is available on the login screen.

WHERE TO LOOK
- Live AR (centre button "Live AR" in the tab bar): point the camera at a wall, then tap a design to place it. Needs a real iPhone; LiDAR is used when present, other iPhones use plane detection.
- AI Room Studio (tab "AI Studio"): take or pick any room photo, choose a design, then tap "Generate Realistic Result". Before the first render the app asks permission to send the photo to Google (Gemini) and NVIDIA (wall detection). A render takes about 20 seconds.
- Aarna (AI assistant): tap the Aarna bar on Home and ask, for example, "marble for a living room wall".
- Account deletion: Profile > Delete Account, or Settings > Delete Account. It deletes the account on our server immediately.

PAYMENTS
The app sells physical stone products. No payment is taken in the app: orders are confirmed and paid on site after verification. AI Room Studio is free on iPhone in this version; there are no digital purchases.

The app is built and published by RAGSPRO (developer account: Bhupender Pratap) for Grazia Stones under the client's authorization.
```

## 3. App Privacy answers (App Store Connect > App Privacy)

Tracking: **No** (no ads, no analytics SDKs, no data brokers). NSPrivacyTracking = false.

| Data type | Collected | Linked to user | Purpose | Notes |
|---|---|---|---|---|
| Name | Yes | Yes | App Functionality | profile, orders |
| Email Address | Yes | Yes | App Functionality | login, contact |
| Phone Number | Yes | Yes | App Functionality | orders, quotes |
| Physical Address | Yes | Yes | App Functionality | delivery address |
| Photos or Videos | Yes | Yes | App Functionality | room photos sent for AI previews; renders saved to the account |
| Other User Content | Yes | Yes | App Functionality | Aarna messages, quote notes |
| User ID | Yes | Yes | App Functionality | account id |
| Purchase History | Yes | Yes | App Functionality | orders, quotes, samples |
| Location, Health, Financial, Contacts, Browsing, Search, Diagnostics, Usage Data | No | | | |

Third parties that receive data for app functionality: Supabase (backend), Google Gemini and NVIDIA (AI previews, only after consent), Google Sign-In / Apple (login).

## 4. Age rating questionnaire
Answer "None" for violence, sexual content, profanity, horror, drugs, gambling, contests. Unrestricted web access: No. User-generated content shared with other users: No. If asked about an AI assistant or chatbot: Yes (Aarna, answers about stone products only). Expected rating 4+.

## 5. Availability, pricing, other ASC settings
- Pricing: Free. Availability: **India only**.
- Content rights: the app shows the client's own product photos (Grazia Stones), no third-party content.
- EU Digital Services Act trader status: not needed while the app is India only.
- China mainland notices (Security Assessment, AIGC): not needed, China is not selected.
- Export compliance: handled by `ITSAppUsesNonExemptEncryption = false` in Info.plist.

## 6. Screenshots (6.9" iPhone, 1320 x 2868, required; 3-6 shots)
1. Home: hero + collections
2. Live AR: a stone design placed on a real wall
3. AI Room Studio: before/after render with the "AI-generated preview" note
4. Aarna chat with recommended designs
5. Stone detail: size, finish, specs, "Request quote / sample"
6. Measure / wall calculator result
Take them on a real iPhone (AR cannot run in the simulator), signed in as the demo account, light theme, no personal data.
