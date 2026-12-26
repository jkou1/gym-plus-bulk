# LiftLog

Personal iPhone workout and meal tracker. The app uses SwiftUI, SwiftData, Swift Charts, VisionKit and HealthKit. The minimum deployment target is iOS 17. The Xcode project uses the local Swift package in `LiftLogCore/`.

## First run

1. Open Xcode on the Mac and review its license. Complete the first launch setup and install the iOS platform if prompted. Xcode 27.3 and the iPhone SDK were present during development.
2. Open this folder in VS Code. Install the recommended Swift extension from the Swift project. Run `swift test --package-path LiftLogCore` in the integrated terminal or select **Test training and nutrition** from Run Task.
3. Open `LiftLog.xcodeproj` in Xcode. Select the LiftLog scheme and an iPhone simulator. Run the app with Command-R. The simulator can exercise manual food and weight entry.
4. For a physical phone, add your Apple Account under Xcode Settings → Accounts. Select the LiftLog target → Signing & Capabilities. Choose your Personal Team and leave automatic signing enabled. If necessary, change the bundle identifier to one you control. Keep that identifier and team consistent for subsequent installs.
5. Connect and unlock the iPhone, trust the Mac if asked, and follow Xcode’s Developer Mode instructions. Select the phone and run the app. Allow camera access when scanning. Enable weight reading in Meals → Weight and targets. Allow notifications for rest alerts.
6. With free signing, rebuild and install over the existing app every seven days. Export a backup before the first refresh. Verify the history and the next workout after updating.

[Apple Personal Team setup](https://developer.apple.com/help/account/basics/about-your-developer-account) · [Swift extension](https://github.com/swiftlang/vscode-swift)

## Start your program

Open Programs → choose a variation → select your week and next training day. The Recent lifts section lets you enter your previous sets as a reference. The calendar starts with your first completed LiftLog workout. Weights for lifts use pounds. Body weight uses kilograms.

The first week of Arms and Delts follows the [published Upper Lower preview](https://www.boostcamp.app/programs/alberto-nu-ez-upper-lower-program). The three other variations use the published day order with estimated prescriptions. Later weeks repeat the template unless you edit them. Compare each week with your current plan. In Programs, open a day to edit exercise names, order, sets, reps, effort, rest and load increments. Leave the default switch off for week-specific edits. Use **Paste exercise list** to review a full day at once. Enter one line per exercise in the format \`Bench press, chest, 3, 8-10, 7-9\` (name, primary muscle, sets, reps, RPE). Choose **Use this list**, then **Save day**. New exercises start with a 90-second rest and a 5 lb increment. The five-day program is an original Push Pull Legs + Upper Lower split.

In Workout, expand a lift, edit the values and tap its circle to log the set. The timer starts at 90 seconds and the exercise’s Rest control adjusts it. Use Options to swap before logging sets. Mark each exercise Done separately, including any performed with zero sets. Finish immediately or let the session close after 30 minutes. The last Done mark determines the recorded end time. Reopening an exercise or adding a set cancels the deadline. Corrections and notes preserve it.

A lift starts at the bottom of its rep range. The next target adds one rep up to the ceiling. When all prescribed sets reach the ceiling at the same load, the target adds the configured increment and resets reps. A recorded RPE above the prescribed maximum holds the target. Open-ended rep prescriptions retain the last rep count. The default increase is 5 lb.

## Meals and weight

Search 5,431 foods from [USDA FoodData Central FNDDS 2021–2023](https://fdc.nal.usda.gov/download-datasets/) offline. The catalog uses nutrient numbers 208, 203, 205 and 204 for calories, protein, carbs and fat per 100 g. To rebuild it, run `python3 Tools/catalog.py path/to/FNDDS.zip` with the USDA survey food CSV archive.

Scanning a previously logged product can use local data. An unfamiliar UPC, EAN or GS1 product QR requires an internet lookup via [Open Food Facts](https://openfoodfacts.github.io/documentation/docs/Product-Opener/v3/products/get-api-v3-product-code/). The app sends the product number and request metadata. Review the amount and tap Add to diary. Use manual entry if the product or nutrient values are missing. Food data from Open Food Facts is available under the [Open Database License](https://world.openfoodfacts.org/terms-of-use).

The initial adult estimate uses [Mifflin–St Jeor](https://pubmed.ncbi.nlm.nih.gov/2305711/) with the selected activity multiplier. The app uses a rough 7,700 kcal per kg conversion to estimate a daily surplus. Protein is 1.8 g/kg, fat is 25% of calories and carbs fill the remainder. These are editable planning assumptions through the profile, informed by [off-season nutrition research](https://pmc.ncbi.nlm.nih.gov/articles/PMC6680710/). Weight gain includes changes in water, fat and lean mass.

The app compares the two previous complete seven-day periods. It needs three days of weights per period, ten logged meal days, an unchanged target over both weeks and average logged intake within 10% of that target. If weekly gain differs from the goal by more than 0.1 kg, it proposes a 100 kcal adjustment using carbohydrates. Your approval applies it. Health imports cover the past 90 days. Review possible duplicate weights in Weight and targets.

## Data and testing

The SwiftData store holds a versioned journal. Each workout has a stable identifier and a copy of its exercise prescriptions. Saving a set commits the journal immediately. The app checks the completion deadline on launch and foreground entry. The volume chart sums weight × reps. The muscle map counts logged sets for the primary muscle.

Workout → gear → Export backup creates a password-protected file. Save it in Files and copy it to your Mac. Keep your password separately. Restore replaces the journal after authentication and confirmation. Export any newer work first. The app uses PBKDF2-HMAC-SHA256 with a random salt and AES-GCM. Health measurements can be fetched again with permission.

The Swift packages contain the rules and encrypted export. The iPhone target contains the views, device integrations and persistence. The Swift tests exercise progression, timer expiry, a four-day training cycle, product codes, portions, adjustment rules and backup integrity. Device checks still needed include camera scanning, notifications while locked, Health permissions, app updates and a full training cycle.

The [implementation plan](https://chatgpt.com/space/page_11e125cce6cc819192af30fcce4e5542) covers the planned version 2 Supabase migration, including stable record IDs, retry tests and recovery checks.
