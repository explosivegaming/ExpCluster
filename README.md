<p align="center">
  <img alt="logo" src="https://avatars2.githubusercontent.com/u/39745392?s=200&v=4" width="120">
  <br>
  <a href="https://github.com/explosivegaming/expcluster/tags">
    <img src="https://img.shields.io/github/tag/explosivegaming/expcluster.svg?label=Release" alt="Release">
  </a>
  <a href="https://github.com/explosivegaming/expcluster/archive/expcluster.zip">
    <img src="https://img.shields.io/github/downloads/explosivegaming/expcluster/total.svg?label=Downloads" alt="Downloads">
  </a>
  <a href="https://github.com/explosivegaming/expcluster/stargazers">
    <img src="https://img.shields.io/github/stars/explosivegaming/expcluster.svg?label=Stars" alt="Star">
  </a>
  <a href="http://github.com/explosivegaming/expcluster/fork">
    <img src="https://img.shields.io/github/forks/explosivegaming/expcluster.svg?label=Forks" alt="Fork">
  </a>
  <a href="https://discord.explosivegaming.nl">
    <img src="https://discordapp.com/api/guilds/260843215836545025/widget.png?style=shield" alt="Discord">
  </a>
</p>
<h1 align="center">ExpGaming Clusterio Repository</h2>

## Explosive Gaming

Explosive Gaming (often ExpGaming) is a server hosting community with a strong focus on [Factorio][factorio] and games with similar themes. We are best known for our weekly reset Factorio server with a vanilla+ scenario where we add new features and mechanics that are balanced with base game progression. Although our servers tend to attract the more experienced players, our servers are open to everyone. You can find us through our [website], [discord], or the public server list with the name ExpGaming.

## Installation

This is a plugin collection for [Clusterio](https://github.com/clusterio/clusterio) which implements all our scenario features.

To use this plugin you must have a clusterio instance running, see [here](https://github.com/clusterio/clusterio?tab=readme-ov-file#installation) for clusterio installation instructions.

These plugins can then be installed via `npm install` or using `npx clusteriocontroller plugin install`. See [our plugin list](#plugins) for all the plugins which are available.

## Building from source

1) Create a `external_plugins` directory within your clusterio instance.
2) Clone this repository into that directory: `git clone https://github.com/explosivegaming/ExpCluster`
3) Install the package dev dependencies: `pnpm install` (`pnpm` is recommended over `npm`)
4) Add supported plugins will be loaded on next controller / host restart.

## Plugins

Each plugin has a readme in its folder with its config, permissions and API.

| Plugin | Description |
|---|---|
| [Scenario (@expcluster/scenario)](exp_scenario/README.md) | The ExpGaming scenario. Adds the commands, guis and control modules, each feature configurable from the web interface. |
| [Roles (@expcluster/roles)](exp_roles/README.md) | Mirrors clusterio roles into the game, and grants roles by online time. |
| [Permission Groups (@expcluster/permission-groups)](exp_groups/README.md) | Syncs Factorio permission groups, and puts players in a group based on their roles. |
| [Player Statistics (@expcluster/player-statistics)](exp_player_statistics/README.md) | Counts statistics such as kills and machines built for each player, across every server. |
| [Reports (@expcluster/reports)](exp_reports/README.md) | Lets players report each other in game or from the web interface, with optional Discord and JSON webhooks. |
| [Server List (@expcluster/server-list)](exp_server_list/README.md) | Shares the details of every instance with the others, for the server list in game. |
| [Discord Auth (@expcluster/discord-auth)](exp_discord_auth/README.md) | Log in to the web interface with Discord, and link Factorio accounts to a Discord account. |
| [Discord Sync (@expcluster/discord-sync)](exp_discord_sync/README.md) | Gives linked players the Discord roles mapped to their clusterio roles. |
| [Grief Detection (@expcluster/grief-detection)](exp_grief_detection/README.md) | Shows moderators what each player built and removed when they leave, through the Chat Relay plugin. |
| [Auto Restart (@expcluster/auto-restart)](exp_auto_restart/README.md) | Restarts hosts, and optionally the controller, that need a restart once nobody is playing on them. |
| [Server UPS (@expcluster/server-ups)](exp_server_ups/README.md) | Shows the UPS the server is running at, toggled with `/server-ups`. |
| [Commands (@expcluster/lib_commands)](exp_commands/README.md) | Lua library for commands with typed arguments, aliases and permission checks. |
| [GUI (@expcluster/lib_gui)](exp_gui/readme.md) | Lua library for defining guis and the toolbar. |
| [Module Utilities (@expcluster/lib_util)](exp_util/README.md) | Lua library with storage, tasks spread over ticks, selection tools and other helpers. |

The last three are libraries the other plugins use. The scenario needs Roles, Reports, Server List, Player Statistics and the three libraries, and seeding its roles also needs Permission Groups.

## Contributing

See [Contributing](CONTRIBUTING.md) for how to make pull requests and issues.

Details of the scenario can also be seen on [Wiki](https://wiki.aperx.org/game/factorio/scenario).

For the locale, access to [Translation](https://translate.aperx.org).

<p align="center"><a href="https://translate.aperx.org/engage/expcluster/"><img src="https://translate.aperx.org/widget/expcluster/multi-auto.svg" alt="translation status"></a></p>

## Releases

| Release* | Release Name | Factorio Version** |
|---|---|---|
| [7.0.2][s7.0.2] | Clusterio Plugin (Release) | [2.1.22][f2.1.22] |
| [7.0][s7.0] | Clusterio Plugin (Beta) | [2.1.7][f2.1.7] |
| [6.4][s6.4] | Farewell Factorio 1.1 | [1.1.110][f1.1.110] |
| [6.3][s6.3] | Feature Bundle 2: Electric Boogaloo | [1.1.101][f1.1.101] |
| [6.2][s6.2] | Mega Feature Bundle | [1.1.32][f1.1.32] |
| [6.1][s6.1] | External Data Overhaul | [1.0.0][f1.0.0] |
| [6.0][s6.0] | Gui / 0.18 Overhaul | [0.18.17][f0.18.17] |
| [5.10][s5.10] | Data Store Rewrite | [0.17.71][f0.17.71] |
| [5.9][s5.9] | Control Modules and Documentation | [0.17.63][f0.17.63] |
| [5.8][s5.8] | Home and Chat Bot | [0.17.47][f0.17.49] |
| [5.7][s5.7] | Warp System | [0.17.47][f0.17.47] |
| [5.6][s5.6] | Information Guis | [0.17.44][f0.17.44] |
| [5.5][s5.5] | Gui System | [0.17.43][f0.17.43] |
| [5.4][s5.4] | Admin Controls | [0.17.32][f0.17.32] |
| [5.3][s5.3] | Custom Roles | [0.17.28][f0.17.28] |
| [5.2][s5.2] | Quality of life | [0.17.22][f0.17.22] |
| [5.1][s5.1] | Permission Groups | [0.17.13][f0.17.13] |
| [5.0][s5.0] | 0.17 Overhaul| [0.17][f0.17.9] |
| [4.0][s4.0] | Softmod Manager | [0.16.51][f0.16.51] |
| [3.0][s3.0] | 0.16 Overhaul | [0.16][f0.16] |
| [2.0][s2.0] | Localization and clean up | [0.15][f0.15] |
| [1.0][s1.0] | Modulation | [0.15][f0.15] |
| [0.1][s0.1] | First Tracked Version | [0.14][f0.14] |

\* Scenario patch releases have been omitted and can be found [here](https://github.com/explosivegaming/scenario/releases).

\*\* Factorio versions show the version they were made for, often the minimum requirement to run the scenario.

[s7.0.2]: https://github.com/explosivegaming/scenario/releases/tag/7.0.2
[s7.0]: https://github.com/explosivegaming/scenario/releases/tag/7.0.0
[s6.4]: https://github.com/explosivegaming/scenario/releases/tag/6.4.0
[s6.3]: https://github.com/explosivegaming/scenario/releases/tag/6.3.0
[s6.2]: https://github.com/explosivegaming/scenario/releases/tag/6.2.0
[s6.1]: https://github.com/explosivegaming/scenario/releases/tag/6.1.0
[s6.0]: https://github.com/explosivegaming/scenario/releases/tag/6.0.0
[s5.10]: https://github.com/explosivegaming/scenario/releases/tag/5.10.0
[s5.9]: https://github.com/explosivegaming/scenario/releases/tag/5.9.0
[s5.8]: https://github.com/explosivegaming/scenario/releases/tag/5.8.0
[s5.7]: https://github.com/explosivegaming/scenario/releases/tag/5.7.0
[s5.6]: https://github.com/explosivegaming/scenario/releases/tag/5.6.0
[s5.5]: https://github.com/explosivegaming/scenario/releases/tag/5.5.0
[s5.4]: https://github.com/explosivegaming/scenario/releases/tag/5.4.0
[s5.3]: https://github.com/explosivegaming/scenario/releases/tag/5.3.0
[s5.2]: https://github.com/explosivegaming/scenario/releases/tag/5.2.0
[s5.1]: https://github.com/explosivegaming/scenario/releases/tag/5.1.0
[s5.0]: https://github.com/explosivegaming/scenario/releases/tag/5.0.0
[s4.0]: https://github.com/explosivegaming/scenario/releases/tag/v4.0
[s3.0]: https://github.com/explosivegaming/scenario/releases/tag/v3.0
[s2.0]: https://github.com/explosivegaming/scenario/releases/tag/v2.0
[s1.0]: https://github.com/explosivegaming/scenario/releases/tag/v1.0
[s0.1]: https://github.com/explosivegaming/scenario/releases/tag/v0.1

[f2.1.22]: https://wiki.factorio.com/Version_history/2.1.0#2.1.22
[f2.1.7]: https://wiki.factorio.com/Version_history/2.1.0#2.1.7
[f1.1.110]: https://wiki.factorio.com/Version_history/1.1.0#1.1.110
[f1.1.101]: https://wiki.factorio.com/Version_history/1.1.0#1.1.101
[f1.1.32]: https://wiki.factorio.com/Version_history/1.1.0#1.1.32
[f1.0.0]: https://wiki.factorio.com/Version_history/1.0.0#1.0.0
[f0.18.17]: https://wiki.factorio.com/Version_history/0.18.0#0.18.17
[f0.17.71]: https://wiki.factorio.com/Version_history/0.17.0#0.17.71
[f0.17.63]: https://wiki.factorio.com/Version_history/0.17.0#0.17.63
[f0.17.49]: https://wiki.factorio.com/Version_history/0.17.0#0.17.49
[f0.17.47]: https://wiki.factorio.com/Version_history/0.17.0#0.17.47
[f0.17.44]: https://wiki.factorio.com/Version_history/0.17.0#0.17.44
[f0.17.43]: https://wiki.factorio.com/Version_history/0.17.0#0.17.43
[f0.17.32]: https://wiki.factorio.com/Version_history/0.17.0#0.17.32
[f0.17.28]: https://wiki.factorio.com/Version_history/0.17.0#0.17.28
[f0.17.22]: https://wiki.factorio.com/Version_history/0.17.0#0.17.22
[f0.17.13]: https://wiki.factorio.com/Version_history/0.17.0#0.17.13
[f0.17.9]: https://wiki.factorio.com/Version_history/0.17.0#0.17.9
[f0.16.51]: https://wiki.factorio.com/Version_history/0.16.0#0.16.51
[f0.16]: https://wiki.factorio.com/Version_history/0.16.0
[f0.15]: https://wiki.factorio.com/Version_history/0.15.0
[f0.14]: https://wiki.factorio.com/Version_history/0.14.0

## License

The Explosive Gaming codebase is licensed under the [MIT](LICENSE)

[factorio]: https://factorio.com
[website]: https://explosivegaming.nl
[discord]: https://discord.explosivegaming.nl
