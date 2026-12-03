<div align="center">

<img src="./banner-original.jpg" width="100%" alt="AQWorlds Classic">

# AQWorlds Classic

An unofficial iOS and iPadOS client for AQWorlds Classic.

</div>

**1.1.14 Unstable.** All accounts on the same iPhone or iPad can see the same saved skill sets and map marks. To start a set, sign in with a character that owns its class. The table below lists the published builds.

## Downloads

| Channel | Version | IPA |
| --- | --- | --- |
| Stable | 1 | [Download Classic IPA (no bot)](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v1/AQWorlds-Classic-1.ipa) |
| Unstable | 1.1.14 | [Download IPA with Skills, Mobs and Bookmark](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v1.1.14-unstable/AQWorlds-Classic-1.1.14-unstable.ipa) |

Classic 1 uses manual touch controls. iOS displays it as **1.0.0**. Unstable **1.1.13** fills the margins with the game’s textured background. The controls are centered in the usable space to the right of the game. On iPad and other screens with a wide margin above or below the game, the controls sit in a row on the right. Mobs and Marks fade in once when you open them. Refreshing the list keeps the panel visible. All three panels respect Reduce Motion. Opening a panel keeps the game centered at the same scale.

| Open | What you can do |
| --- | --- |
| **Skills** | Choose a class from the signed-in character’s bag, select a set, then tap **Start** or **Stop**. All accounts on this device can view saved sets. Starting a set requires its class. Tap **Edit** to see the casting order and the class’s four numbered skill names once its skill bar has loaded. Swipe left on a skill to delete it. |
| **Mobs** | Tap a monster to jump to its cell. If its spawn has a usable entrance pad, the app can land there. The jump clears the previous combat target and stops any active skill rotation. You choose when to attack. Search by name, cell or spawn ID to distinguish monsters with the same name. |
| **Marks** (Bookmark) | Tap **Mark current location** to save the map, room number, cell and entrance pad on this device. Select a bookmark to return. A bookmark in another map or numbered room makes one join request. Swipe left to delete a bookmark. |

**Skill conditions.** New skills use the next ready skill in order. Turn on **Wait for cooldown** to hold that step. **Use rules** starts off. Combine Health, Mana or Party HP in points or percent with named auras on yourself or your target. Party HP checks living party members in the current cell. Each step can require all conditions or any one of them. Aura rules support presence, absence and stack counts.

**Timing.** Turn on **Reset on target change** to restart the combo when you switch monsters. **Cooldown wait limit** applies to the whole set in milliseconds (0 means unlimited). **Delay before cast** applies to one skill (0 means immediate). Both timings default to 0.

**Targeting and travel.** In **Skills**, **Selected** uses the monster you tap in the game. **Auto in room** picks a monster in the current cell and approaches it using its normal attack range. **Mobs** can jump to a listed monster’s cell on the loaded map, even on a first visit or while the monster is respawning. It uses the game’s travel controls and stays in the same numbered room. Landing is at a player entrance, which can be some distance from the monster. The list closes once the game reports arrival. If the route is unavailable or the game does not confirm the jump, the reason appears at the top of the list. Bookmarks check the saved cell and entrance and correct the pad at most once. You can cancel a pending jump from either map list. [Skua’s Auto and Jump controls](https://github.com/auqw/Skua/blob/master/usage.md) · [Grimlite Rev toolbar](https://auqw.github.io/d/guide.html)

**Interface preview.** [Open Skills on iPhone in 1.1.12](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v1.1.12-unstable/AQWorlds-Classic-1.1.12-Menu-open.png). The [1.1.13 simulator run](https://github.com/krittayot611/aqworlds-classic-ios/actions/runs/47047907713) captured the start of the Mobs fade on iPad. The [1.1.14 simulator tests](https://github.com/krittayot611/aqworlds-classic-ios/actions/runs/47117150376) confirmed a single fade when opening Mobs and Marks on iPhone and iPad.

<details>
<summary>Version history and earlier downloads</summary>

| Version | Previous number | Edition or feature |
| --- | --- | --- |
| [1](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1) | 0.1.9 | Classic touch controls (no bot) |
| [1.1.1](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.1-unstable) | 0.1.10 | Map reader |
| [1.1.2](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.2-unstable) | 0.1.11 | Bot controls and skill rotation |
| [1.1.3](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.3-unstable) | 0.1.12 | Saved skill sets by class |
| [1.1.4](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.4-unstable) | 0.1.13 | Health, mana and named aura conditions |
| [1.1.5](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.5-unstable) | 0.1.14 | Cooldown switches and swipe to delete |
| [1.1.6](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.6-unstable) | — | Named skills, map monsters and bookmarks |
| [1.1.7](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.7-unstable) | — | Separate right-edge features, map-wide monster selection and a simpler skill overview |
| [1.1.8](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.8-unstable) | — | Dedicated side toolbar, start/stop inside Skills and one-tap cell and pad travel |
| [1.1.9](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.9-unstable) | — | Reset on target change, cooldown wait limit, per-skill delay, named aura stack counts and bookmark pad correction |
| [1.1.10](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.10-unstable) | — | Compact right-side tools, a fixed game view, same-room mob jumps and more reliable bookmark arrivals |
| [1.1.11](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.11-unstable) | — | Centered right-side controls and travel-only Mobs jumps |
| [1.1.12](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.12-unstable) | — | Edge-to-edge background, matching panel fades and Mobs jumps to unvisited cells |
| [1.1.13](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.13-unstable) | — | Fixed the double flash when opening Mobs and Marks |
| [1.1.14](https://github.com/krittayot611/aqworlds-classic-ios/releases/tag/v1.1.14-unstable) | — | Shared skill sets and map marks across accounts on one device |

</details>

## About

AQWorlds Classic is an independent client for the original AdventureQuest Worlds on iPhone and iPad.

Artix's [experimental launcher](https://www.artix.com/experiments/ArtixExperimentalLauncher) already provides Android access. This project was created to give iOS and iPadOS players a practical way to play the classic game, with touch controls and a sideloadable app.

The client loads official game content and connects to the existing AQWorlds servers. An internet connection and an existing AQWorlds account are required.

## Login and account privacy

Sign in on the official AQWorlds login screen inside the app. The game sends your login directly to Artix at `game.aq.com` over HTTPS. The iOS launcher does not store or log your AQWorlds username or password, or send either to a server run by this project. [View the login configuration](https://github.com/krittayot611/aqworlds-classic-ios/blob/a1ca22548169227072808189a3fa4f94f2ed5b23/Main.as#L324)

The game has its own options to remember your username and password on this device. Leave both unchecked if you do not want the game to remember your login. HTTPS protects the connection to Artix. A modified IPA or a compromised device can still expose your credentials.

## Development status

The project is in active development. Current work focuses on display layout, touch input, stability and compatibility across iPhone and iPad. Use Grimlite Rev or Skua as the reference for every new feature. Check how the corresponding tool behaves and how players operate it, then adapt those steps for touch on iPhone and iPad. Keep controls inside the safe area, provide touch targets of at least 44 × 44 points, and let lists scroll on smaller screens.

Report problems through [GitHub Issues](https://github.com/krittayot611/aqworlds-classic-ios/issues). Include your device model, OS version, app version and the steps needed to reproduce the issue. Screenshots are helpful for display problems.

## Installation

Install the IPA with [Sideloadly](https://sideloadly.io/) on Windows or macOS.

1. Install Sideloadly and complete the setup requirements for your computer.
2. Download the IPA for your chosen channel.
3. Connect your iPhone or iPad by USB, unlock it and select **Trust** when prompted.
4. Open Sideloadly, select your device and drag the IPA into the window.
5. Enter your Apple ID, select **Start** and complete authentication.
6. If required, trust the signing profile in **Settings → General → VPN & Device Management**. On iOS or iPadOS 16 and later, enable **Settings → Privacy & Security → Developer Mode**, then restart and confirm.

**Updates:** Install the new IPA over the existing app using the same Apple ID, signing team and bundle ID settings. Re-sign the app when its provisioning profile expires.

## Compatibility

| Platform | Requirements | Status |
| --- | --- | --- |
| iPhone | 64-bit device, iOS 12.0 or later (12.2 for Unstable 1.1.11) | iOS build available |
| iPad | 64-bit device, iOS 12.0 or later (12.2 for Unstable 1.1.11), or iPadOS | iOS build available |
| 32-bit iOS devices | — | Not supported |
| Android | — | No build provided by this project |
| Windows, macOS and Linux | — | No desktop game build provided |

Windows and macOS are supported as installation hosts through Sideloadly. Device compatibility testing is ongoing.

## Disclaimer

**Play at your own risk.** This is a third-party client with optional skill automation. Artix prohibits botting and third-party programs and may terminate accounts for violating those rules. [AQWorlds Rules and Guidelines](https://www.aq.com/lore/guides/AQWRules)

AQWorlds and its game content, artwork and trademarks belong to Artix Entertainment. This is an independent, unofficial project, with no affiliation, endorsement or support from Artix Entertainment.

AI tools are used to assist with implementation, debugging and documentation.

The software is provided as is, without warranty. Access to AQWorlds remains subject to Artix Entertainment's terms and policies.
