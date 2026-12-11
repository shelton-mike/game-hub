# Game Hub

One Android app for all of our games, played over the internet with registered players.
Built with Godot 4.7, plus a [Nakama](https://heroiclabs.com/nakama/) game server for accounts and online matches.

| Game | Status |
|---|---|
| Pass the Pigs | Online ✓ |
| Rook Over the Top | Online ✓ (two phones only: hands are secret) |
| Sequence | Online ✓ (two phones only: hands are secret) |

## How it fits together

```
Login ──► Pick a game ──► Room screen ──► game table
                          (start a room / join by code / quick match / one phone)
```

- `hub/Online.gd` handles the connection to the server: accounts, rooms and sending messages. It offers the same calls the old NearbyBridge plugin did (`sendJson`, `peer_connected`, `payload_received` and so on), so each game's network code barely changes.
- `hub/Games.gd` is the list of games shown in the picker.
- `games/<game>/` holds each game's own files. Pass the Pigs lives in `games/pigs/`. Its `PigsNet.gd` is the original `NetworkSync.gd` with only the transport swapped, so the host phone still runs the rules exactly as before.
- Player accounts are email + password + a player name. Each phone remembers everyone who has signed in on it ("Continue as …") without storing passwords.

## 1. Start the server on your PC (for testing)

1. Install **Docker Desktop** and start it.
2. In a terminal, from this repo's `server` folder, run `docker compose up -d`.
3. To check it's running, open http://localhost:7351 for the admin console (log in as `admin` / `password`). You can see the registered players there.

Stop it with `docker compose down`. Your player accounts are kept.

## 2. Run the app

- **On the PC:** open this folder in Godot 4.7 and press Play. The server address `127.0.0.1` works as-is.
- **On phones:** export with the included Android preset (*Project → Export → Android*). On the sign-in screen, set **Server** to your PC's Wi-Fi address (in PowerShell, run `ipconfig` and use the IPv4 address, for example `192.168.1.50`). The phones need to be on the same Wi-Fi as the PC. If Windows asks whether Docker may accept connections on private networks, allow it.

Playing with people away from home needs the server on a cloud machine. That's a later step.

## Adding a game

1. Copy its files into `games/<id>/`. Rename its `GameManager`/`NetworkSync` autoloads to unique names, e.g. `RookGame`/`RookNet`.
2. Make its net script look like `games/pigs/PigsNet.gd`: use `Online` instead of the Nearby plugin, and keep its own message handling.
3. Register both scripts as autoloads in `project.godot` and add an entry to `hub/Games.gd`.

## Tests

`tests/E2E.tscn` plays two headless copies of the app against each other through a server:

```
godot --headless res://tests/E2E.tscn -- --role=host
godot --headless res://tests/E2E.tscn -- --role=guest     # second terminal
```

Add `--quick` to both commands to test quick match instead of room codes.
Add `--server=192.168.0.103` (or any address) to both to test against a server on another machine.

`tests/RookE2E.tscn` does the same for Rook, playing one full round with simple bots (same `--role` and `--server` options).
`tests/RookShot.tscn` (run with a window, not `--headless`) saves pictures of the Rook table to Godot's user data folder.

`tests/SequenceE2E.tscn` does the same for Sequence: two copies open the real board screen and take 12 turns each by tapping cards and spaces, then print a fingerprint of the board that must match. `tests/SequenceShot.tscn` (with a window) saves a picture of the board.

## Sequence notes

- Hand cards are 76×95 (were 54×84, which drew at about 54×68 because the card art is 4:5), so they show about 40% larger. Change `HAND_CARD_SIZE` in `games/sequence/BoardUI.gd` to adjust.
- The guest phone keeps the latest board in `SeqGame`, and asks the host for it (`REQUEST_SYNC`) when its board screen opens, so the first deal can't be missed.
- The board has a **‹ Leave** button in its top bar.

## Rook notes

- Rook's table was designed for a 1080×1920 screen while the hub uses 720×1280. The table switches the window to its own size while open and switches back when you leave, so its layout didn't need to change.
- The table has a **‹ Leave** button (the standalone game had none) that returns to the room screen.
- The room screen hides **Play on this phone** for games marked `"single": false` in `hub/Games.gd`.

## Before going public

- Change `defaultkey` in both `server/docker-compose.yml` and `hub/ServerConfig.gd`, change the console password, and serve over HTTPS.
