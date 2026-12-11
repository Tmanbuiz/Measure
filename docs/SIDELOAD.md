# Install by sideloading

Every push to main builds an unsigned `WianTribeMeasure.ipa` (in the "Build iPhone app" workflow, after the tests and the simulator launch pass). Download the newest one here:

https://github.com/Tmanbuiz/Measure/releases/download/sideload/WianTribeMeasure.ipa

The file is unsigned. Your sideloading app signs it with your Apple ID when it installs it.

## SideStore or AltStore (on the iPhone)

1. Download the .ipa in Safari. It goes to the Downloads folder in Files.
2. Open SideStore or AltStore → **My Apps** → **+**, then pick `WianTribeMeasure.ipa`.
3. The first time, turn on **Developer Mode** if iOS asks: Settings → Privacy & Security → Developer Mode.

## Sideloadly (on a computer)

1. Connect the iPhone with a cable and open Sideloadly.
2. Drag the .ipa in, enter your Apple ID and press **Start**.

## Good to know

- With a free Apple ID, sideloaded apps stop opening after 7 days. Refresh it in SideStore or AltStore before then. Apps signed with a paid developer account last longer.
- To update, install the newer .ipa over the old one. Your saved measurements stay.
- TestFlight (docs/TESTFLIGHT.md) is still the route to the App Store.
