# Pane Tree: vertical tabs as a tree for Tern

A [Tern](https://github.com/stencil-hq/tern) terminal plugin that turns the vertical tabs in the sidebar into a tree. It shows the panes of every split tab, how long they have been working, and which coding agents need you: omp, Claude Code, Codex and others.

| List, dark | Options, dark | List, light | Options, light |
| --- | --- | --- | --- |
| <img src="assets/list-dark.png" width="180" alt="A sidebar with three groups of links at the top, Needs you, Working and Open omps, above the tabs of two hosts. A split tab shows its two panes under it."> | <img src="assets/options-dark.png" width="180" alt="The same sidebar with the List options menu open at its foot: thirteen options, most of them checked."> | <img src="assets/list-light.png" width="180" alt="The same list in the light theme."> | <img src="assets/options-light.png" width="180" alt="The same menu in the light theme."> |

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
- **Open omps** has every open omp (Oh My Pi) by its tab's name, with its session, host and state. The one you are in is highlighted.

With remote hosts attached, each host gets a heading that stays in sight while you scroll its tabs. Click it to fold the host, or its <kbd>+</kbd> to open a tab there. A host that lost its connection offers **Retry**.

## How do I install it?

```sh
tern plugin install github.com/hypn4/tern-pane-tree/plugin
```

The list replaces Tern's own in the sidebar right away. If your tabs are at the top of the window, run **Vertical tabs** from the command palette first.

> [!NOTE]
> Install it only on the machine that shows the window. Tabs on remote hosts are in the list without installing anything there.

## How do I switch back to Tern's tabs?

Press the shortcut, or run **Switch between Pane Tree and Tern's side tabs** from the command palette. Do the same to return. Tern remembers your choice.

| System | Shortcut |
| --- | --- |
| macOS | <kbd>⌃</kbd> <kbd>⌘</kbd> <kbd>S</kbd> |
| Windows, Linux | <kbd>Ctrl</kbd> <kbd>Alt</kbd> <kbd>Shift</kbd> <kbd>Z</kbd> |

## How do I choose what it shows?

Click **List options** at the foot of the list, or right-click a heading. The menu stays open while you choose, and each machine keeps its own choices.

| Option | Default | Effect |
| --- | --- | --- |
| Needs you | On | Shows the group of panes that need you. |
| Working | On | Shows the group of agents at work. |
| Working: builds and servers too | Off | Adds other running commands to that group. |
| Open omps | On | Shows the group of open omp sessions. |
| Open omps: tab name | On | Titles each of their rows with the name you gave the tab, and puts the session's name under it. When off, the session's name is the title. |
| Open omps: host | On | Names the host on each of their rows, when there are several. |
| Open omps: host below | On | Puts the host on a line of its own, below the session's name. When off, both share a line, which makes the rows lower but cuts long names shorter. |
| Open omps: state | On | Shows on each row whether it is idle, working or waiting. |
| Panes of split tabs | On | Lists the panes under a split tab. When off, the tab shows the most pressing status among them. |
| Icons | On | Shows an icon on every row: the session's own, or the program's. |
| Icons: background | On | Draws them on a square. When off, they stand alone, in the color of the text where they have none of their own. |
| Icons: color | On | Shows them in color. When off, they are gray. |
| Icons: in names | On | Keeps the icon that omp puts in front of a session's name. When off, only the one at the start of the row is left. |

When Tern's language is Korean, the group headings and the list options are in Korean. Everything else is in English.

### What does each option change?

The pictures in each table show the same tabs, with only the named options changed.

**Open omps** can leave out each detail on its own:

| Default | Tab name off | Host off |
| --- | --- | --- |
| <img src="assets/options/omps-default.png" width="230" alt="Four omp rows, each titled with its tab's name, with the session's name and the host on two lines underneath and the state at the end."> | <img src="assets/options/omps-no-tab.png" width="230" alt="The same rows, titled with the session's name, with only the host underneath."> | <img src="assets/options/omps-no-host.png" width="230" alt="The same rows with only the session's name underneath."> |
| **Host below off** | **State off** | **Tab name, host and state off** |
| <img src="assets/options/omps-one-line.png" width="230" alt="The same rows with the session's name and the host on one line, both cut short."> | <img src="assets/options/omps-no-state.png" width="230" alt="The same rows without waiting, idle or a running time at the end."> | <img src="assets/options/omps-least.png" width="230" alt="Four rows of one line each, with just the session's name."> |

**Icons** can lose their color or their square, or go altogether:

| Default | Color off | Background off |
| --- | --- | --- |
| <img src="assets/options/icons-default.png" width="230" alt="Rows with icons on white, gray and blue squares. The sessions' names start with the same icon again."> | <img src="assets/options/icons-gray.png" width="230" alt="The same rows, with the blue square turned gray."> | <img src="assets/options/icons-no-background.png" width="230" alt="The same rows, with plain icons in the color of the text and no squares."> |
| **In names off** | **Background and in names off** | **Icons off** |
| <img src="assets/options/icons-not-in-names.png" width="230" alt="The same rows with their squares, and session names that start with a word."> | <img src="assets/options/icons-plain.png" width="230" alt="One plain icon at the start of each row, and none in the names."> | <img src="assets/options/icons-off.png" width="230" alt="Rows that start with the name. The icon in front of a session's name is still there."> |

> [!TIP]
> To remove every icon, turn off both **Icons** and **Icons: in names**.

Two options add rows or take them away:

| Option | Off | On |
| --- | --- | --- |
| Working: builds and servers too | <img src="assets/options/working-agents.png" width="230" alt="The Working group with one coding agent."> | <img src="assets/options/working-all.png" width="230" alt="The Working group with a dev server above the agent."> |
| Panes of split tabs | <img src="assets/options/panes-off.png" width="230" alt="A split tab on one row, with the waiting badge of one of its panes."> | <img src="assets/options/panes-on.png" width="230" alt="The same tab with its two panes underneath, each with its own status."> |

## How do I update or remove it?

Tern doesn't update plugins by itself. Install it again with `--force` to replace your copy with the latest version:

```sh
tern plugin install github.com/hypn4/tern-pane-tree/plugin --force
```

If you linked a clone instead, run `git pull` in it. See [Releases](https://github.com/hypn4/tern-pane-tree/releases) for what changed.

To remove it, run `tern plugin remove pane-tree`. Tern's own tabs come back.

## What should I know?

- A time with a `+`, such as `4m+`, is a minimum: the work was already running when Pane Tree started.
- **Open omps** only has the sessions that run in Tern, not those in other terminals.
- The plugin asks for no capabilities and starts no programs.

> [!WARNING]
> Tern has no public way to replace its tab list yet, so the plugin hides it by Tern's internal class names. It is tested with Tern 1.0.3 on macOS, and a Tern update can break it. It has not been tried in a window on Windows or Linux.

If the list itself fails, Tern's own tabs come back by themselves.

## How do I work on it?

Clone the repository and link it. Tern then reloads the plugin whenever you save a file in `plugin/`:

```sh
git clone https://github.com/hypn4/tern-pane-tree
tern plugin link tern-pane-tree/plugin
```

Run `./check.sh` after a change or a Tern update. It checks the types, the rows and the list in a Tern without a window. It runs on macOS and needs `tern` and [`luau`](https://luau.org) (`brew install luau`); the first run downloads [`luau-lsp`](https://github.com/JohnnyMorganz/luau-lsp).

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
