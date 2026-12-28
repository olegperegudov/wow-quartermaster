<p align="center">
  <img src="docs/logo.png" width="160" alt="Quartermaster logo" />
</p>

<h1 align="center">Quartermaster</h1>

<p align="center">Set how many potions, food and reagents to keep. At the auction house the shopping list is already made.</p>

<p align="center">
  <b>Only what is short, and exactly how many to buy</b><br/>
  <b>One click at the bank puts the extra away and takes out what is missing</b>
</p>

## Get it

<p align="center">
  <a href="https://github.com/olegperegudov/wow-quartermaster/releases/latest/download/Quartermaster.zip"><img src="https://img.shields.io/badge/Download-Quartermaster.zip-c8901a?style=for-the-badge" alt="Download Quartermaster.zip" /></a>
</p>

1. **Unzip** it into `World of Warcraft/_forever_/Interface/AddOns/`. You should end up with `AddOns/Quartermaster/Quartermaster.toc`.
2. **Restart the game**, or type `/reload` if you are updating.
3. Type `/qm` and drop an item from your bags on the window.

Or hand it to your AI agent: *"Install the WoW addon github.com/olegperegudov/wow-quartermaster"*. Updating is the same request again. Every version is on the [releases page](https://github.com/olegperegudov/wow-quartermaster/releases).

**You need [Auctionator](https://www.curseforge.com/wow/addons/auctionator) for the shopping list.** Without it you only get the stock window and the bank button.

## What you have, what you keep, what to buy

Red is short, green is stocked. The gold number is how many to buy. Type the number to keep, or use the arrows next to it.

![The stock list](docs/screenshots/stock.jpg)

## Small when you are busy

Fold the window into a slim column: icons and counts, the emptiest on top. Tick **Hide stocked when folded** and only what is short stays in it.

![The folded window](docs/screenshots/folded.jpg)

## At the auction house

Open it and Auctionator holds a list called **Quartermaster**. Bought something? The red button rebuilds the list.

## At the bank

**Balance** sorts your bags and bank, puts the extra into the bank and takes out what is missing, so your bags hold exactly what you set. **Count bank** counts what is in the bank too.

## Good to know

- It does not buy anything by itself: it makes the list, you do the buying.
- Balance sorts all your bags and your bank first, so items will change places.
- Each character has its own list. Stock on your alts is not counted.
- A key for the window: Esc > Options > Keybindings > AddOns > Quartermaster.

## Something wrong, or missing?

[Open an issue](https://github.com/olegperegudov/wow-quartermaster/issues/new/choose). A screenshot and one line on what you expected are plenty. Issues are read, and they decide what comes next.

## More

What changed: [CHANGELOG.md](CHANGELOG.md). Made for WoW Forever, free, MIT license.

<sub>World of Warcraft is a trademark of Blizzard Entertainment. This is a fan-made addon, not affiliated with Blizzard.</sub>
