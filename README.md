# Wtaxi

**Wtaxi is in beta.** Expect rough edges, and please report problems on the [Issues page](https://github.com/Yufok1/wtaxi/issues).

Wtaxi turns summon ads into a station departures board. See who is selling, where to and for how much, then ask with one click. If you're a Warlock, run your own queue from the same window.

Type `/wtaxi` to open it.

## Install

1. On this page, click **Code**, then **Download ZIP**, and unzip it.
2. Copy the inner `Wtaxi` folder, the one with `Wtaxi.toc` in it, into the `Interface/AddOns` folder of your WoW Forever install.
3. Restart the game, then type `/wtaxi`.

## Riders

- **One board for every ad.** Wtaxi reads the summon and Mage portal ads already in your chat, so sellers don't need the addon.
- **Search and alerts.** Type a place to find it, or watch a place and hear when someone advertises it.
- **One-click Ask.** It sends the seller one whisper.
- **Favorites and blocking** for the sellers you like and the ones you don't.

## Warlocks

- **A queue.** Whispers and chat requests for a summon to where you are line up while you're on duty.
- **Invite, summon, get paid.** Each step is one button, and Wtaxi checks that the full price was paid.
- **Find helpers.** Short on people to click the portal? One click posts a request, and anyone who answers goes on your list.
- **Post your ad** to the channel you pick, one click at a time.

## Works alone, or with Wuber

You don't need any other addon for the board, the ads or the queue. Bookings are different: they come from the separate [Wuber](https://www.curseforge.com/wow/addons/wuber) addon, so you need it installed to take them.

With Wuber installed, turn **Wuber on** and go **on duty**. You're then listed for Wuber riders, and their bookings land in your queue.

## What it does by itself

- **Nobody is invited or summoned without your click.** Wtaxi never turns your party into a raid.
- **Wuber bookings are accepted automatically** while you're on duty with Wuber on, up to the queue limit you set. They pause while you're away, in combat, dead or in an instance.
- **Wuber riders get automatic updates** about their place in line and their ride.
- **Wuber opens for a moment to load its drivers.** If Wuber is installed but not connected, opening Departures runs Wuber's own open command and hides its window straight away. Wuber then joins its channel and asks for the driver list.
- **Wtaxi never touches your gold.** You trade as normal.

## Good to know

- Made for WoW Forever, in English. It only reads ads written in English. Your listing is always where you're standing.
- `/wtaxi demo` shows example rows. Nothing is sent until you type `/reload`.
- `/wtaxi calm` turns off the portal and light effects.
- `/wtaxi help` lists the other commands.

Made by Toasteedo. Wtaxi is free and open source under [GPL 3](LICENSE). It is a separate addon, not made or endorsed by Wuber's author or by Blizzard Entertainment.
