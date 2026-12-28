# Pane Tree: vertical tabs as a tree for Tern

A [Tern](https://github.com/stencil-hq/tern) terminal plugin that turns the vertical tabs in the sidebar into a tree. It shows the panes of every split tab, how long they have been working, and which coding agents need you: omp, Claude Code, Codex and others.

The same three tabs, in Tern's own list and in Pane Tree:

| Before: Tern's own tabs | After: Pane Tree |
| --- | --- |
| <img src="assets/before.png" width="280" alt="Tern's own list with three tabs: api, web and renderer. Marks point out that status shows as a dot on the icon, and that the two panes of web share one row."> | <img src="assets/after.png" width="280" alt="The same tabs in Pane Tree. Groups at the top have what needs you, what is working and every open omp, above the tabs with their folders. Marks point out the badges that say waiting and done, the running time, and the two panes of web, each on a row of its own."> |

In both themes, with a second host and the options menu open:

| List, dark | Options, dark | List, light | Options, light |
| --- | --- | --- | --- |
| <img src="assets/list-dark.png" width="180" alt="A sidebar with three groups of links at the top, Needs you, Working and Open omps, above the tabs of two hosts. A split tab shows its two panes under it. Marks point out that the links are titled with their tabs' names."> | <img src="assets/options-dark.png" width="180" alt="The same sidebar with the List options menu open at its foot, leading to the options of Needs you, Working, Open omps, Tabs and Icons. Marks point out the click on the button, then the pick in the menu."> | <img src="assets/list-light.png" width="180" alt="The same list in the light theme."> | <img src="assets/options-light.png" width="180" alt="The same menu in the light theme."> |

## What does it show?

Every tab keeps its place, with its folder or the command it runs and, when it is split, its panes underneath. A row counts the time while something runs in it, and gets a badge when it wants your attention:

| Badge | Meaning |
| --- | --- |
| `waiting` | An agent asked a question and waits for your answer. |
| `failed` | A command or an agent ended with an error. |
| `alert` | Something rang the terminal bell. |
| `done` | It finished, and you haven't looked yet. |

Three groups at the top link straight to a pane:

- **Needs you** has the panes with a badge, the most pressing first. It leaves out the tab you are looking at.
- **Working** has the coding agents at work, in the order they started.
- **Open omps** has every open omp (Oh My Pi), idle or not. The one you are in is highlighted.

Each of their rows goes by its tab's name, with the session's name and the host under it. A tab you haven't named goes by its session's name, with its folder under it.

With remote hosts attached, each host gets a heading that stays in sight while you scroll its tabs. Click it to fold the host, or its <kbd>+</kbd> to open a tab there. A host that lost its connection offers **Retry**.

## How do I install it?

```sh
tern plugin install github.com/hypn4/tern-pane-tree/plugin
```

The list replaces Tern's own in the sidebar right away. If your tabs are at the top of the window, run **Vertical tabs** from the command palette first.

> [!NOTE]
> Install it only on the machine that shows the window. Tabs on remote hosts are in the list without installing anything there.

## How do I update or remove it?

Tern doesn't update plugins by itself. Install it again with `--force` to replace your copy with the latest version:

```sh
tern plugin install github.com/hypn4/tern-pane-tree/plugin --force
```

If you linked a clone instead, run `git pull` in it. See [Releases](https://github.com/hypn4/tern-pane-tree/releases) for what changed.

To remove it, run `tern plugin remove pane-tree`. Tern's own tabs come back.

## How do I switch back to Tern's tabs?

Press the shortcut, or run **Switch between Pane Tree and Tern's side tabs** from the command palette. Do the same to return. Tern remembers your choice.

| System | Shortcut |
| --- | --- |
| macOS | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>S</kbd> |
| Windows, Linux | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>Shift</kbd> <kbd>Z</kbd> |

## How do I choose what it shows?

Click **List options** at the foot of the list and pick a part of it, or right-click a heading to go straight to its options. The menu stays open while you choose, and each machine keeps its own choices. **All options** leads back to the parts.

| 1. Pick a part | 2. Choose what it shows | Or right-click its heading |
| --- | --- | --- |
| <img src="assets/options/menu-parts.png" width="230" alt="The List options menu above its button, with Needs you, Working, Open omps, Tabs and Icons. Marks point out the click on the button, then the pick of Open omps."> | <img src="assets/options/menu-options.png" width="230" alt="The options of Open omps in the same place, each with a check mark, and All options below them. A mark says that what is checked is shown."> | <img src="assets/options/menu-heading.png" width="230" alt="The options of Working, open right under that group's heading. A mark points out the right-click on the heading."> |

**Needs you**, **Working** and **Open omps** have the same options, and each group keeps its own:

| Option | Default | Effect |
| --- | --- | --- |
| The group's name | On | Shows the group. |
| Tab name as title | On | Titles each row with the name you gave its tab. When off, the session's name is the title. |
| Other name below | On | Shows the other one of those two names under the title, or the folder of a tab without a name. |
| Host | On | Names the host, when there are several. |
| Host on its own line | On | Puts the host on a line below the names. When off, it shares theirs, which makes the rows lower but cuts long names shorter. |
| Status | On | Shows the badge or how long the work has been running, and `idle` in **Open omps**. |
| Builds and servers too | Off | In **Working** only: adds other running commands to the agents. |

**Tabs** are the rows under the hosts:

| Option | Default | Effect |
| --- | --- | --- |
| Folder or command | On | Shows a tab's folder, or the command it runs, under its name. |
| Status | On | Shows the badge or the time on tabs and their panes. |
| Panes of split tabs | On | Lists the panes under a split tab. When off, the tab shows the most pressing status among them. |

**Icons** are the same all over the list:

| Option | Default | Effect |
| --- | --- | --- |
| Icons | On | Shows an icon on every row: the session's own, or the program's. |
| Background | On | Draws them on a square. When off, they stand alone, in a color of their program or session. |
| Color | On | Shows them in color. When off, they are gray. |
| In session names | On | Keeps the icon that omp puts in front of a session's name. When off, only the one at the start of the row is left. |

When Tern's language is Korean, the group headings and the list options are in Korean. Everything else is in English.

### What does each option change?

Each table starts with the default. The other pictures show the same tabs with only the named options changed, and the yellow marks show where and how.

A **group**, here **Open omps**, can leave out each detail on its own:

| Default | Tab name as title off | Other name below off |
| --- | --- | --- |
| <img src="assets/options/group-default.png" width="230" alt="Four rows, each titled with its tab's name, with the session's name and the host on two lines underneath and the status at the end."> | <img src="assets/options/group-session-first.png" width="230" alt="The same rows, titled with the session's name, with the tab's name and the host underneath."> | <img src="assets/options/group-one-name.png" width="230" alt="The same rows with only the host under the tab's name."> |
| **Host off** | **Host on its own line off** | **Status off** |
| <img src="assets/options/group-no-host.png" width="230" alt="The same rows with only the session's name underneath."> | <img src="assets/options/group-one-line.png" width="230" alt="The same rows with the session's name and the host on one line, both cut short."> | <img src="assets/options/group-no-status.png" width="230" alt="The same rows without waiting, idle or a running time at the end."> |

**Working** can add what isn't an agent:

| Default | Builds and servers too on |
| --- | --- |
| <img src="assets/options/working-agents.png" width="230" alt="The Working group with one coding agent."> | <img src="assets/options/working-all.png" width="230" alt="The Working group with a dev server above the agent."> |

**Tabs** can be lower, quieter or without their panes:

| Default | Panes of split tabs off |
| --- | --- |
| <img src="assets/options/tabs-default.png" width="230" alt="Three tabs, each with its folder underneath. The split one has its two panes under it, each with its own status."> | <img src="assets/options/tabs-no-panes.png" width="230" alt="The split tab on one row, with the waiting badge of one of its panes."> |
| **Folder or command off** | **Status off** |
| <img src="assets/options/tabs-no-folder.png" width="230" alt="The same tabs on one line each, closer together."> | <img src="assets/options/tabs-no-status.png" width="230" alt="The same tabs without badges and times."> |

**Icons** can lose their color or their square, or go altogether:

| Default | Color off | Background off |
| --- | --- | --- |
| <img src="assets/options/icons-default.png" width="230" alt="Rows with icons on white, gray and blue squares. The sessions' names start with the same icon again."> | <img src="assets/options/icons-gray.png" width="230" alt="The same rows, with the blue square turned gray."> | <img src="assets/options/icons-no-background.png" width="230" alt="The same rows, with plain icons and no squares, each session's and program's in a color of its own."> |
| **Background and color off** | **In session names off** | **Icons off** |
| <img src="assets/options/icons-plain.png" width="230" alt="The same rows, with plain icons in the color of the text."> | <img src="assets/options/icons-not-in-names.png" width="230" alt="The same rows with their squares, and session names that start with a word."> | <img src="assets/options/icons-off.png" width="230" alt="Rows that start with the name. The icon in front of a session's name is still there."> |

> [!TIP]
> To remove every icon, turn off both **Icons** and **In session names**.

## What should I know?

- A time with a `+`, such as `4m+`, is a minimum: the work was already running when Pane Tree started.
- **Open omps** only has the sessions that run in Tern, not those in other terminals.
- The plugin asks for no capabilities and starts no programs.

> [!WARNING]
> Tern has no public way to replace its tab list yet, so the plugin hides it by Tern's internal class names. It is tested with Tern 1.0.6 on macOS and Windows, and a Tern update can break it. It has not been tried in a window on Linux.

If the list itself fails, Tern's own tabs come back by themselves. If it only got stuck because the computer slept or stalled, the list returns after a few seconds.

## How do I work on it?

Clone the repository and link it. Tern then reloads the plugin whenever you save a file in `plugin/`:

```sh
git clone https://github.com/hypn4/tern-pane-tree
tern plugin link tern-pane-tree/plugin
```

Run `node check.mjs` after a change or a Tern update. It checks the types, the rows and the list in a Tern without a window. It runs on macOS and Windows and needs `tern` and [Node.js](https://nodejs.org), on macOS also [`luau`](https://luau.org) (`brew install luau`). The first run downloads [`luau-lsp`](https://github.com/JohnnyMorganz/luau-lsp), and on Windows `luau` too.

<details>
<summary>How do the parts fit together?</summary>

```mermaid
flowchart LR
  tern["Tern"] -->|"tabs, panes, agents, hosts"| window["window.luau"]
  window -->|"snapshot"| model["model.luau"]
  model -->|"rows"| window
  window -->|"rows and texts"| ui["ui.luau"]
  ui -->|"clicks"| window
  window -->|"focus, rename, close"| tern
```

| File | Role |
| --- | --- |
| [`plugin/window.luau`](plugin/window.luau) | Reads Tern, sends the list its rows and carries out clicks. |
| [`plugin/model.luau`](plugin/model.luau) | Turns what Tern reports into rows. It never calls Tern, so it is tested on its own. |
| [`plugin/ui.luau`](plugin/ui.luau), [`plugin/ui.css`](plugin/ui.css) | Draw the rows. |
| [`plugin/hide-native.css`](plugin/hide-native.css) | Hides Tern's own list. The only file that uses Tern's internal names. |
| [`plugin/locales/`](plugin/locales) | The texts in English and Korean. |
| [`tests/`](tests) | The row tests, and scenarios that click through the list. |

</details>

## License

[MIT](LICENSE)
