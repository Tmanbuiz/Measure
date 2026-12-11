# Upload to TestFlight without a Mac

The **Upload to TestFlight** workflow builds WianTribe Measure, signs it with your Apple Developer account and uploads it to App Store Connect. Then you install it on your iPhone with Apple's **TestFlight** app.

## One-time setup

### 1. Add four GitHub secrets

github.com/Tmanbuiz/Measure → **Settings** → **Secrets and variables** → **Actions** → **New repository secret**.

Use the same values as the WianTribe Keyboard repository. GitHub can't copy secrets between repositories, so they have to be entered again here.

| Name | Value |
|---|---|
| `APPLE_TEAM_ID` | your Team ID (developer.apple.com → Account → Membership details) |
| `ASC_KEY_ID` | the API key's Key ID |
| `ASC_ISSUER_ID` | the Issuer ID shown above the list of API keys |
| `ASC_KEY_P8` | the whole contents of the `AuthKey_XXXX.p8` file, including the BEGIN and END lines |

If you no longer have the .p8 file: App Store Connect → **Users and Access** → **Integrations** → **App Store Connect API** → **Generate API Key**, role **Admin**, then download the new file. Apple lets you download it only once. If you make a new key, update the Keyboard repository's secrets too, or keep using the old key there.

### 2. Run the workflow once

github.com/Tmanbuiz/Measure → **Actions** → **Upload to TestFlight** → **Run workflow**.

The first run registers the bundle ID `com.wiantribe.measure` for you, then stops with a message asking you to create the app. That's expected.

### 3. Create the app in App Store Connect

appstoreconnect.apple.com → **Apps** → **+** → **New App**:

- Platform: iOS
- Name: WianTribe Measure (add a word if the name is taken)
- Primary language: English
- Bundle ID: `com.wiantribe.measure`
- SKU: `wiantribe-measure`
- User access: Full access

### 4. Run the workflow again

It takes about 15 minutes. Apple then processes the build for 10 to 30 minutes.

## Installing on your iPhone

1. App Store Connect → WianTribe Measure → **TestFlight**. Add yourself under **Internal Testing** if you're not there yet.
2. Open **TestFlight** on your iPhone and install WianTribe Measure.

The app says it uses only standard encryption, so TestFlight shouldn't ask the export compliance question.

## If a run fails

The reason appears at the top of the run page. The usual causes:

- **Missing secrets**: add the four secrets from step 1.
- **Apple rejected the API key**: one of the three key secrets has a typo, or the .p8 contents are incomplete.
- **The API key isn't allowed**: the key needs the Admin role.
- **Create the app in App Store Connect first**: do step 3.
