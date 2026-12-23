# ExpGaming - Grief Detection

Shows moderators what each player built and removed, when that player leaves:

```
[Dev One] Ada built 30 and removed 5 (score 25), deconstruction planner uses: 1
```

The score is what they built minus what they removed. It is a hint for where to look, not proof. The numbers are those of Player Statistics:

- Marking an entity for deconstruction counts as removing it, also when the mark is cancelled later. An entity that is marked and then mined by hand counts twice.
- Clearing marks with the planner counts as a planner use.
- Entities destroyed with weapons are not counted.

## Requirements

- [Player Statistics](../exp_player_statistics/README.md) counts what players do. Without it nothing is checked.
- [Chat Relay](https://github.com/PHIDIAS0303/chat_relay) delivers the message to Discord. It is optional, without a version that supports `chatRelay` nothing is shown.

The message is on by default and only goes to Chat Relay's maintenance channel, so it waits until that is set up. The channel, the wording and turning it off are all in Chat Relay's settings.

Nothing is reported when:

- the player built and removed nothing, and did not use a deconstruction planner
- the server stopped, the controller restarted or the host lost its connection while they were online, because the numbers could be incomplete
- the instance has not been restarted since Player Statistics was updated

Chat Relay sends up to 5 messages at once and then one per second, so some can be missing when many players leave together.

## Permissions

`exp_grief_detection.exempt` leaves a player out. It is not granted by default, but roles with every permission, such as admins, have it.
