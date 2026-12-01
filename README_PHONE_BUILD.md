# Tiriri Scalper Android project — version 1.1

This is an Android WebView app for informational M5 market signals and manual HFM MT5 trade confirmation. It is not an automated trading bot and does not connect to or place orders in an HFM account.

## Markets
- XAU/USD (Gold)
- EUR/USD
- GBP/USD
- USD/JPY
- USD/CHF

## Signal method
- 5-minute candles (M5)
- EMA 9 and EMA 21 direction
- RSI 14 confirmation
- ATR 14 for indicative stop-loss (1.5 × ATR) and take-profit (3 × ATR), giving a nominal 2:1 reward/risk ratio

Signals are informational, not guaranteed. Confirm the live HFM quote, spread, symbol specifications and stop rules in MT5.

## Build an APK using an Android phone (GitHub Actions)
1. Open your existing `tiriri-scalper-android` GitHub repository.
2. Upload the CONTENTS of this ZIP into the repository, preserving folder paths. Allow GitHub to replace the existing files.
3. Open the repository's **Actions** tab.
4. Select **Build Tiriri Scalper APK** and tap **Run workflow** (or wait for the push build to start).
5. Wait for the workflow to finish successfully. Open the completed run and download the artifact named `Tiriri-Scalper-debug-apk`.
6. Extract the downloaded ZIP and locate `app-debug.apk`.

### Important installation note
GitHub-hosted builds may generate a different Android debug signing key on each run. If Android says the update is incompatible or the app cannot be installed over the old version, the signatures may differ. Uninstall the old Tiriri Scalper app, then install the new APK. **Uninstalling clears the app's locally saved API key**, so make sure you have your Twelve Data key available to enter again. Do not share or commit the API key to GitHub.

If GitHub's mobile interface hides an option, open Chrome's menu and enable **Desktop site**.

## API key and data
- Requires internet access and a Twelve Data API key.
- Provider access, symbol formats, quotas and plan limits can change. Some symbols or intervals may not be available on every plan.
- The API key is stored in the app's local WebView storage on the phone. Avoid using public/shared devices.

## Risk warning
- Default balance is $10 and default risk is 1% ($0.10).
- The position-size calculator requires a broker-verified USD value per 1.00 lot for a 1.00 price move. Do not use guessed contract/tick values.
- Gold, forex pairs and JPY pairs can have different contract and tick specifications. Verify each symbol in HFM MT5.
- If HFM's minimum trade volume would risk more than the selected risk budget, skip the trade. Do not force an order.
- Suggested SL/TP are based on ATR and must be checked against the live quote and broker rules.

## Scope and limitations
- Manual execution only: this app does not log in to HFM, read account balance, or execute trades.
- Test on a demo account first. Signals and calculations are not financial advice.
- The debug APK is for testing and is not a Play Store release.
