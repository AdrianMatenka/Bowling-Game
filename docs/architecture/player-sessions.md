# Player and game-session foundation

This layer prepares the game for a future pre-game setup flow without introducing menus or changing the current single-player gameplay.

## PlayerData

One participant's stable identity and controller configuration:

- player_id: session-local unique ID.
- display_name: name shown by future menus and scoreboard.
- controller_ip: address used by the future controller manager.
- controller_connected: connection state, updated by the controller layer.
- game_data: mode-specific progress and scoring data.

The player model does not own a DSU socket and does not depend on a particular game mode.

## GameSession

One configured match:

- Supports 1-4 players.
- Rejects empty names/addresses and duplicate names/addresses.
- Preserves insertion order as the initial turn order.
- Exposes the current player and round-robin turn advancement.
- Stores a game_mode_id, initially classic_bowling.
- Locks player configuration after start().

## Deliberate scope

This is data and session logic only. It does not yet connect multiple phones, change the existing BowlingController, change GameManager scoring, or add UI. Those changes should be layered on top after this foundation is tested.

The current game remains on its existing single-controller path.
