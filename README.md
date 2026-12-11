# Game Hub

One Android app for all of our games, played over the internet with registered players.
Built with Godot 4.7, plus a [Nakama](https://heroiclabs.com/nakama/) game server for accounts and online matches.

| Game | Status |
|---|---|
| Pass the Pigs | Online ✓, against the computer, or two players on one phone |
| Rook Over the Top | Online ✓, or one phone against the computer (hands are secret, so no shared-phone mode) |
| Sequence | Online ✓, or one phone against the computer |
| Cribbage | Online ✓, or one phone against the computer |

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

`tests/CribRulesTest.tscn` (headless, one copy) checks cribbage scoring on known hands (a 29 hand, flushes, double and triple runs, nobs, pegging) and plays 30 computer-vs-computer games to make sure every game reaches 121.
`tests/CribE2E.tscn` plays a whole cribbage game between two copies through the server, using the real table and the computer player's choices (same `--role` and `--server` options). It also checks the guest never receives the host's hand or the crib before the show.
`tests/CribShot.tscn` (with a window) saves pictures of the discard, pegging and show screens.

## Pass the Pigs notes

- The table uses the hub's look:
  - The top row has **‹ Leave** and **Scoring**.
  - Each player has a panel with their name, score out of 100 and status ("Your turn", "Rolling...", "Hog call!", "Winner!"). Your panel is on the left, and the player who is rolling gets a gold outline.
  - Below the panels are the turn pot and the two pigs, then **Roll the pigs** (gold) and **Bank 15** (the button shows the pot).
  - The hog call window, the scoring sheet and the win screen match the same look.
- Messages use names: "Sam is rolling...", "Sam banked 20 pts! Passing pigs to Alex.", "Sam wins". Online, the names come from the players' accounts. On one phone the players are "Player 1" and "Player 2", and against the computer they are You and Computer.
- `tests/PigsShot.tscn` (with a window) saves pictures of the table, the hog call window and the win screen.

- **Play the computer:** you are Player 1 and the computer is Player 2. The computer banks at about 20 points a turn. It takes more risk when it's behind or when you're close to 100, and less when it's ahead or near 100 itself (`bot_should_bank` in `games/pigs/GameManager.gd`).
- The computer never makes hog calls. You can make them on its turn: it waits about 2.6 seconds before its first throw, and doesn't throw while the hog call window is open.
- `tests/PigsCpuTest.tscn` plays a whole game against the computer on the real table, including one hog call. Run it headless, or with a window to save a picture.
- The sounds restart the audio player instead of calling `clear_buffer()`, which Godot 4.7 refuses while the player is running.

## Cribbage notes

- Written for the hub (it isn't a port). The files are in `games/cribbage/`:
  - `CribScore.gd` holds the scoring rules.
  - `GameManager.gd` (autoload `CribGame`) runs the game.
  - `CribNet.gd` handles networking.
  - `CribBot.gd` is the computer player.
  - `Table.gd` builds the screen.
  - `CribCard.gd` and `CribBoard.gd` draw the cards and the pegging board in code, so there are no image files.
- Standard two-player rules, to 121:
  - Six cards each, two to the crib.
  - His heels (a jack turned as the starter) scores 2 for the dealer.
  - Pegging scores 15s, 31s, pairs, runs, go and last card. "Go" is automatic: when you can't play, the game says it for you.
  - In the show, the non-dealer counts first, then the dealer's hand, then the crib. The first player to reach 121 wins at once, even mid-hand.
  - A crib flush needs all five cards. There are no skunks or muggins.
- The host phone runs the rules. The guest's copy of the state has the host's cards and the crib blanked out until the show, so the cards can't be read off the guest phone.
- **Play the computer** plays against `CribBot`, which picks discards by averaging every possible starter.

## Sequence notes

- **Play the computer:** you are player 1 (blue, goes first) and the computer is player 2 (red). `games/sequence/SeqBot.gd` scores every legal move by how much it builds its own lines of five and blocks yours, and only spends a jack when it's worth it. If a card has no open space, it swaps the card first, as the rules allow.
- `tests/SeqCpuTest.tscn` plays games against the computer on the real board (`-- --games=N`, and `--random` to make player 1 play any legal move). In testing the computer beat random play 10 out of 10, and beat its own strategy playing as player 1 in 7 of 10 games.
- Fixed a Godot 4.7 error in the win vibration (`FeedbackManager.gd`) that stopped the win celebration.

- Hand cards are 76×95 (were 54×84, which drew at about 54×68 because the card art is 4:5), so they show about 40% larger. Change `HAND_CARD_SIZE` in `games/sequence/BoardUI.gd` to adjust.
- The guest phone keeps the latest board in `SeqGame`, and asks the host for it (`REQUEST_SYNC`) when its board screen opens, so the first deal can't be missed.
- The top of the board has **‹ Leave** and **Show all moves**, then a panel for each player with their chip colour, name and sequences. Your panel is on the left, and the player whose turn it is gets a gold outline. Messages use names too ("Waiting for Sam..."), as do the win screen and the reconnect message. Names come from the players' accounts. Against the computer, the panels say You and Computer.

## Rook notes

- **Play the computer** (`RookBot.gd`): the computer is player 2 and you deal first. It:
  - bids up to a limit set by its high cards and longest suit;
  - buries its 4 weakest non-trump, non-scoring cards in the nest;
  - names its strongest suit as trump;
  - leads its top side-suit cards;
  - wins tricks as cheaply as it can, and spends a trump only when the trick has points;
  - otherwise throws away its cheapest card.
- `tests/RookCpuTest.tscn` plays whole matches against the computer on the real table. Add `-- --games=10` for a series, and `--random` for a random opponent. The computer won 10 of 10 matches against random play. With a window, it saves `rook_cpu.png`.

- Rook's table was designed for a 1080×1920 screen while the hub uses 720×1280. The table switches the window to its own size while open and switches back when you leave, so its layout didn't need to change.
- The top of the table has **‹ Leave** (the standalone game had none) and a strip showing the bid, the trump colour and the goal. Below that is a panel for each player with their name, score and status: "Your bid", "Bidding...", "Bid 70", "25 this round". Your panel is on the left, and the player whose move it is gets a gold outline. Messages, trick labels and the round summary use names instead of "Opponent". The background, buttons and centre panel match the hub's look.
- The cards' coloured band, number and points now stretch with the card. They used fixed sizes, so in the trick area they sat short and off-centre.
- The room screen shows **Play the computer** for games marked `"computer": true` in `hub/Games.gd` (it calls the net script's `start_vs_computer()`), and hides **Two players, one phone** for games marked `"single": false`.

## Before going public

- Change `defaultkey` in both `server/docker-compose.yml` and `hub/ServerConfig.gd`, change the console password, and serve over HTTPS.
