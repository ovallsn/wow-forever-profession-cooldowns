# Profession Cooldowns

Track crafting cooldowns across your characters in **WoW: Forever**. A compact, movable panel shows who can make each recipe and how long remains, with personal chat alerts when a cooldown is nearly ready or ready to use.

> The images below are original UI mockups with fictional sample data. They show the intended look; they are not captures from a live game client.

## Preview

![Profession Cooldowns panel preview](docs/screenshots/panel-preview.png)

![Personal chat alerts preview](docs/screenshots/chat-preview.png)

## Features

- Keeps discovered profession cooldowns from multiple characters in the same game account.
- Shares saved cooldowns across every character on that WoW account; each row names the character that owns it.
- Automatically discovers professions from the game's profession window; it has no fixed profession list and scans learned recipe cooldowns in professions added later too.
- Tracks the Salt Shaker item cooldown for Leatherworking characters as well as recipe cooldowns.
- Shows the full character name, recipe, recipe icon and remaining time in hours and minutes, without a realm label.
- Opens a gear menu for size, Spanish/English language, early warning time and ready alerts, with a one-click panel centering option.
- Starts at a compact 85% size. The settings menu adjusts panel size from 60% to 130% and saves it automatically.
- Refreshes the countdown and checks alerts once per minute while you are logged in.
- Opens and closes from a circular minimap icon positioned just outside the minimap; drag it around the edge to move it. The custom teal-and-brass badge has no square frame or extra minimap tracking ornament.
- Click a recipe row for the character you are playing to open that profession and filter to the recipe. WoW: Forever may block the profession-open call; if it does, open the profession with the game's own button and click the row again. Rows for other characters and professions this character does not know do nothing. Row actions are blocked during combat, with a brief local chat reminder.
- Prints private reminders to your local chat window. It never sends messages to Say, party, raid or guild chat.
- Skips reminders that elapsed while the game was closed.
- Includes a manual timer command for cooldowns the client API does not expose.

## Install manually

1. Download `ProfessionCooldownsValls-0.1.0-beta.1.zip` from [Releases](https://github.com/ovallsn/wow-forever-profession-cooldowns/releases) and extract it. You can also download the repository ZIP and use its `addon/ProfessionCooldownsValls` folder.
2. Copy the `ProfessionCooldownsValls` folder into your WoW: Forever AddOns folder:

   ```text
   World of Warcraft/_forever_/Interface/AddOns/ProfessionCooldownsValls/
   ```

3. Make sure `ProfessionCooldownsValls.toc` is directly inside that folder.
4. Restart WoW: Forever. On the character-select screen, open **AddOns** and enable **Profession Cooldowns** if needed.
5. Log in to each character and open each profession once so the addon can discover its recipes and cooldowns.

The folder and SavedVariables use the unique identifier `ProfessionCooldownsValls`; the display name remains **Profession Cooldowns**. The data is saved locally for the game account and does not sync across different accounts or computers.

## Use

- Left-click the round badge beside the minimap to toggle the panel.
- To find a recipe, click that same character's row in the panel. The addon tries to open the profession and filters the recipe list by its name. If WoW: Forever blocks the profession-open call, use the game's own profession button and click the row again. The addon filters the recipe; it does not select it for crafting. Row clicks have no effect in combat, aside from a brief local reminder.
- Click the gear in the panel header to set its size, language and chat alerts, or center the panel with one click.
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

This WoW: Forever beta targets interface `16001`. Open each profession once per character so the game client exposes its recipes; the addon then scans every learned recipe with a cooldown. This discovery is not limited to Alchemy, Tailoring or Leatherworking, and new professions are picked up automatically when opened. On upgrade, log into each character once so previously saved timers can be linked to its full name; if a profession's timers do not appear, open that profession once. Profession and recipe names are kept in the language returned by the game client; addon controls and messages can be set to Spanish or English. If the client does not expose a timer, add it manually with `/profcool add`. Salt Shaker is a separate item cooldown read through the item's cooldown API.
