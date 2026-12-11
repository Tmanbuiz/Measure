# Market launch checklist — WianTribe Measure

## Brand and positioning
**WianTribe Measure** — "Measure your space. Find what fits. Plan with confidence."
Audience: homeowners, renters, decorators, and DIY shoppers.
The differentiator is measurement plus guidance for curtains, furniture and room planning—not professional surveying.

## Must pass before App Store submission
- [ ] Swift tests and GitHub Actions main-branch builds pass.
- [ ] Real-device camera/RoomPlan/AR measurements pass the accuracy plan.
- [ ] Local JSON recovery, backup, delete and save-failure paths have been checked.
- [ ] VoiceOver, Dynamic Type, minimum tap sizes, low-light contrast, and French copy have been reviewed.
- [ ] App Store screenshots show genuine in-app screens; camera screenshots taken on a real iPhone.
- [ ] App Store privacy answers accurately describe the current app, including local-only backups.
- [ ] App Support contact, privacy URL, and terms/support site are working.
- [ ] TestFlight testers validate the end-to-end tasks and report confusing moments.
- [ ] Check App Store Connect signing/provisioning, app details and review notes before upload.

## Test tasks with target users
- Take and save a basic measurement in under one minute.
- Measure a window and determine curtain length and pack count without instruction.
- Paste a metric product listing and check the converted sizes.
- Scan and export a room plan on LiDAR hardware.
- Save and reopen annotated results in Library.

Measure task-completion rates, observed errors, time-to-first-result, return usage and user trust.

## Revenue hypothesis
Consider a generous free tier plus a one-time Pro unlock (tentative test range CA$9.99–19.99).
Do not enable a paywall without real App Store Connect product IDs, verified StoreKit purchases, restore-purchases handling, an entitlement model, and market testing.
Do not promise cloud sync, collision checking, exact accuracy, or contractor-grade plans until implemented and validated.

## Final manual steps
An Apple Developer account, signing configuration, real iPhone testing, and an explicit App Store submission remain necessary. CI source-build success alone does not publish the app.

## Project organization QA
- [ ] Create a project and check it appears in Library and on Home.
- [ ] Save a measurement, window plan and room scan to the active project.
- [ ] Move older saved items between projects with Library context menus.
- [ ] Rename a project, relaunch the app, and verify all associations remain intact.

- [ ] Verify `https://wiantribe.com/measure` and `https://wiantribe.com/measure/privacy` are live and show Measure-specific information; do not use the general website privacy policy as a substitute without reviewing it.
