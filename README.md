<img src="./banner-original.jpg" width="100%" alt="AQWorlds Classic">

# AQWorlds Classic

Play the original AdventureQuest Worlds on iPhone or iPad with touch controls. This unofficial client loads the game from Artix and connects to the existing AQWorlds servers. You'll need an AQWorlds account and an internet connection.

## Downloads

| Edition | What's included | Download |
| --- | --- | --- |
| **Stable · 2** | Touch controls, Skills, Mobs and Marks | [Stable 2 IPA](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v2/AQWorlds-Classic-2.ipa) |
| Legacy · Classic 1 | Manual touch controls | [Classic 1 IPA](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v1/AQWorlds-Classic-1.ipa) |

Stable 2 promotes the tested 1.1.15 build. iOS displays Stable 2 as **2.0.0**. Classic 1 appears as **1.0.0** in iOS. Since **1.1.14**, every login on the same device shares saved skill sets and map marks. Editing or deleting an entry affects all accounts on that installation.

[Release notes and older downloads](https://github.com/krittayot611/aqworlds-classic-ios/releases)

## Install or update

Use a 64-bit iPhone or iPad and a Windows PC or Mac with [Sideloadly](https://sideloadly.io/).

1. Download the IPA above. Connect your device by USB, unlock it and tap **Trust** if prompted.
2. Open Sideloadly, select your device and drag in the IPA. Enter your Apple ID, click **Start** and finish signing in.
3. If prompted, trust the signing profile under **Settings → General → VPN & Device Management**. On iOS or iPadOS 16 and later, enable **Developer Mode** under **Settings → Privacy & Security**, restart and confirm.

**Updating an existing installation?** Install the new IPA over the current app using the same Apple ID, signing team and bundle ID to keep your saved data. Re-sign when the provisioning profile expires.

## Using the toolbar in Stable 2

The toolbar sits along the right side of the game. Opening a panel keeps the game at the same scale. All three panels respect Reduce Motion.

### Skills

Choose a class and a saved set, then tap **Start**. Tap **Stop** in the same panel to end the rotation. You can browse and edit saved sets from any account on this device. To run one, the current character needs the class in its bag.

Tap **Edit** to arrange the casting order. The four numbered skills show their names once the class's skill bar loads. Swipe left on a skill to remove it. For targeting, **Selected** uses the monster you tap. **Auto in room** chooses a monster in the current cell and approaches within normal attack range.

<details>
<summary>Cooldowns, timing and conditions</summary>

| Setting | Behavior |
| --- | --- |
| Wait for cooldown | By default the rotation moves to the next ready skill. Enable this to wait at the current step. |
| Cooldown wait limit | Maximum wait in milliseconds, shared by the whole set. The default of 0 allows an unlimited wait. |
| Delay before cast | Delay in milliseconds for an individual skill. The default of 0 casts immediately. |
| Reset on target change | Restart the rotation when you switch monsters. |
| Use rules | Off by default. Require any or all conditions for a step. Health, Mana and Party HP accept points or percentages. Party HP counts living members in the current cell. Aura conditions can check presence, absence or stack count on you or your target. |

</details>

### Mobs

Tap a monster to jump to its cell in the current map and numbered room. Search by name, cell or spawn ID if several monsters share a name. A jump stops the current rotation and clears your target. Tap a monster in the game when you're ready to attack.

You can jump to an unvisited cell or a respawning monster. Mobs follows the map door when one is available. On a direct jump, if the game places you in the center, Mobs looks for a side entrance in the loaded cell and requests it once. The list closes when the game confirms arrival. If the jump fails, the reason appears at the top of the list.

### Marks

Tap **Mark current location** to save the map, room number, cell and entrance pad. Tap a saved mark to return, or swipe left to delete it. Marks stay visible while a map loads. For a different map or numbered room, the client sends one join request, checks where you landed and corrects the pad at most once. You can cancel a pending jump in either Marks or Mobs.

## Login and privacy

Sign in on the AQWorlds login screen inside the app. The game sends your credentials directly to Artix at `game.aq.com` over HTTPS. The launcher does not store or log your username or password. The game's own **remember username** and **remember password** options can save them on the device. Leave both unchecked on a shared device. [Login configuration](https://github.com/krittayot611/aqworlds-classic-ios/blob/a1ca22548169227072808189a3fa4f94f2ed5b23/Main.as#L324)

## Testing and bug reports

The 1.1.15 simulator checks cover doors with matching cell names and correction of a center landing to a side entrance. Physical-device testing for this build is still pending. [Test run](https://github.com/krittayot611/aqworlds-classic-ios/actions/runs/47185031913) · [Skills on iPhone (1.1.12 screenshot)](https://github.com/krittayot611/aqworlds-classic-ios/releases/download/v1.1.12-unstable/AQWorlds-Classic-1.1.12-Menu-open.png)

When reporting a bug, include your device model, OS version, app version and the steps that reproduce it. For a layout issue, attach a screenshot. [Open an issue](https://github.com/krittayot611/aqworlds-classic-ios/issues)

## Project notes

**Play at your own risk.** Artix prohibits botting and third-party programs and may terminate accounts for rule violations. [AQWorlds Rules and Guidelines](https://www.aq.com/lore/guides/AQWRules)

AQWorlds, its artwork and its trademarks belong to Artix Entertainment. This independent project is unaffiliated with Artix and is provided as is, without warranty. AI tools assist with implementation, debugging and documentation.
