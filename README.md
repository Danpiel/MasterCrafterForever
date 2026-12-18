# MasterCrafter Forever, with local fixes

A fork of [MasterCrafter Forever](https://www.curseforge.com/wow/addons/mastercrafter-forever) by Antonio Terrón, the profession addon for WoW Forever. All credit for the addon goes to its author.

Branch `upstream` holds the releases as published on CurseForge, unchanged (now 1.22.15). Branch `main` is the latest release with the fixes below merged in; in the code each fix is marked `(local fix)`.

## Fixes

- **K opens MasterCrafter.** With *Replace the game's profession window* on, K (or the Professions micro button) opens MasterCrafter instead of the game's professions book (in WoW Forever: the game's profession window on its book page), as the book's *MasterCrafter* button did; K again closes it. This works from login, before any profession has been opened. The book still opens when the classic interface is chosen, and in combat.
- **Craft right after switching profession.** Choosing another profession inside MasterCrafter (its tab, or a recipe of another profession) now opens it in the game too. Create works at once and crafts the recipe you chose, instead of asking to press Create again or falling back to the first recipe.
- **The hidden game window in combat.** Opening a profession during a fight no longer triggers `ADDON_ACTION_BLOCKED`; the game's window is moved off screen after the fight.

## Updating from upstream

For a new release: check out `upstream`, replace its files with the new release (keep `.gitattributes`), commit it as `MasterCrafter Forever <version> as released on CurseForge`, then merge `upstream` into `main`.

## In the game

`Interface\AddOns\MasterCrafterForever` is a junction to this repository, so the game loads the working copy. Lua changes need `/reload`; a changed file list in the `.toc` needs a game restart.
