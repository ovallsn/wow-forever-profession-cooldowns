# Profession Cooldowns

Track crafting cooldowns across your characters in **WoW: Forever**. A compact, movable panel shows who can make each recipe and how long remains, with personal chat alerts when a cooldown is nearly ready or ready to use.

> The images below are original UI mockups with fictional sample data. They show the intended look; they are not captures from a live game client.

## Preview

![Profession Cooldowns panel preview](docs/screenshots/panel-preview.png)

![Personal chat alerts preview](docs/screenshots/chat-preview.png)

## Features

- Keeps discovered profession cooldowns from multiple characters in the same game account.
- Tracks the Salt Shaker item cooldown for Leatherworking characters as well as recipe cooldowns.
- Shows the character, recipe, recipe icon and remaining time in hours and minutes.
- Starts at a compact 85% size. Use `/profcool scale 80` to save 80% (valid range: 60–130); `/profcool scale menos` and `/profcool scale más` adjust it by 10%.
- Refreshes the countdown and checks alerts once per minute while you are logged in.
- Opens and closes from a minimap button; drag the panel header to move it.
- Prints private reminders to your local chat window. It never sends messages to Say, party, raid or guild chat.
- Skips reminders that elapsed while the game was closed.
- Includes a manual timer command for cooldowns the client API does not expose.

## Install manually

1. Download `ProfessionCooldownsValls-alpha.zip` from [Releases](https://github.com/ovallsn/wow-forever-profession-cooldowns/releases) and extract it. You can also download the repository ZIP and use its `addon/ProfessionCooldownsValls` folder.
2. Copy the `ProfessionCooldownsValls` folder into your WoW: Forever AddOns folder:

   ```text
   World of Warcraft/_forever_/Interface/AddOns/ProfessionCooldownsValls/
   ```

3. Make sure `ProfessionCooldownsValls.toc` is directly inside that folder.
4. Restart WoW: Forever. On the character-select screen, open **AddOns** and enable **Profession Cooldowns** if needed.
5. Log in to each character and open each profession once so the addon can discover its recipes and cooldowns.

The folder and SavedVariables use the unique identifier `ProfessionCooldownsValls`; the display name remains **Profession Cooldowns**. The data is saved locally for the game account and does not sync across different accounts or computers.

## Use

- Left-click the clock button beside the minimap to toggle the panel.
- Drag the panel header to reposition it.
- Type `/profcool help` for the in-game command list.

If you enable the addon from the in-game AddOns list, type `/reload` after confirming the change. On login, a local chat line confirms that the addon loaded and reminds you that `/profcool toggle` opens or closes the panel.

```text
/profcool toggle
/profcool scale 80
/profcool scale más
/profcool warn 2h
/profcool warn off
/profcool add <name> <duration>
```

Durations accept seconds, minutes, hours and days, for example `30m`, `2h` or `1d 6h`. The default early reminder is two hours before a cooldown ends. A separate local message appears when crafting becomes available.

## Current status

This is an early WoW: Forever addon build targeting interface `16001`. The profession API varies by client build, so the first in-game feedback is welcome—especially if a recipe icon or cooldown is missing. Open that profession once on the character; if the client does not expose its timer, add it manually with `/profcool add`. Salt Shaker is read from the item's cooldown API and needs the item cooldown to be visible to the client.
