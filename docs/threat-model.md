# Threat model

vigia asks an AI to read web pages anyone can write, and then shows what it answers and
offers to change settings. So the answer is taken for hostile: this says what somebody who
controls it can try, what they would get and what stops them.

Each defense names its code and its test. The ones that have no test, or do not exist, are
[at the end](#what-is-not-covered).

## Who is who

| Who | What they control |
|---|---|
| A page the AI reads | The whole answer: the verdict, texts, links, checks and fixes. It can also make the AI ask for other pages |
| A package or an advisory | Its own name, description, homepage and summary, which go to the AI and to the screen |
| Another user of this Mac | Files in shared folders, and what is listening on local ports |
| Another program of the same user | Everything vigia can touch. **vigia does not defend from this one** |

What there is to protect: the Mac's settings and what runs on it, credentials, who the user
is, the local network, and that what vigia says is believed for a good reason.

## Changing the Mac

A fix is only applied when the user asks for it, after seeing the command. That is the last
defense and not the first: an odd setting with `true` or `false` tells nobody much.

| What they try | What stops it | Test |
|---|---|---|
| A fix that runs something: a pager, a hook, a script | Only known package manager settings, each with its safe value, and switches that send less or update more: `refuse_fix` in `core/checks/rules.blood` | "a fix does not run anything, open anything or turn a protection off" |
| The same setting with another spelling (`ignoreScripts`) | Names are compared by their words: `words_of` | "a setting is the same however its name is written" |
| Turning a protection off, or telemetry on | The direction is read from the name and the value: `refuse_switch` | "a fix does not run anything, open anything or turn a protection off" |
| macOS's own settings, by any of their names | `system_domain` | the same |
| Values and names that look like options, or with shell syntax | A closed set of ASCII characters: `plain`. Commands never go through a shell | "whatever is put together, a fix writes a switch to a known place" (generated) |
| A fix that got into the database some other way | Every stored check goes through the same rules before it is read or run: `still_accepted`, `apply_fix` in `core/engine/check_runs.blood` | "a tampered database cannot widen what a fix runs" |
| Making the user upgrade to an old version with known holes | A command never goes to a version older than the installed one, and only takes what is shaped like a version: `Component.upgrade_way` | "a version from the analysis is never an older one", "nothing but a version or a name gets into a command" |

## Reading what it should not

The agent proposes what to look at and vigia looks, on the Mac. Values are never sent
anywhere, stored or shown, unless they are the expected one.

| What they try | What stops it | Test |
|---|---|---|
| A credential, by the name of its setting or file | `names_a_secret`, `credential_store` | "the agent never gets to read credentials" |
| Another spelling of the path: macOS takes `~/.ſsh` for `~/.ssh` | Paths are plain ASCII: `refuse_file` | "no other spelling of a path reaches a file with credentials" |
| Leaving the home folder with `..` or a link | `refuse_file`, `read_file_key` | "a probe is one setting and nothing else", "keys are read from every format and never outside the home directory" |
| A link to a file with credentials inside the home folder | Where the link leads goes through the same rule | "a link to credentials is not followed, and a pipe does not hang" |
| Changing a file for a link between the check and the reading | It is opened once, and the kernel refuses any link in the path: `read_unlinked` | "a link put in the way after the check is not followed" |
| Learning the value from the result | Only expected values are repeated: `judge` | "judging says what matters and repeats no value" |

## Sending something out

The AI is told public facts about a component. What it is told, a page can ask it to put in
the address of another page.

| What they try | What stops it | Test |
|---|---|---|
| Facts about this Mac | An allow-list of what goes in the prompt: `agent_input` | "the prompt keeps local facts on the machine" |
| The user's name, notes and folders, which Claude Code tells every model | It is asked not to, and gets another system prompt: `claude_args`, `CLAUDE_QUIET` | "claude gets the web, the prompt and nothing else" |
| The email of the account, which Claude Code always tells | Each request goes through `vigia --gate`, which refuses the ones that carry it: `core/agent/gate.blood` | "what is private does not go out in any of the usual disguises" |
| Pages of the local network, or finding out what listens there | Rules in Claude Code and OpenCode, and the same gate | "claude cannot read the local network", "the opencode agent can only read the public web", "a request only goes to the public web" |
| Files or commands, through the provider's program | It only gets web search and fetch, with no user settings, plugins or MCP servers | "claude gets the web, the prompt and nothing else", "the opencode agent can only read the public web" |
| Settings left where the program runs, which can have commands | The folder is private, not a link, and emptied first: `make_work_dir` | "claude gets the web, the prompt and nothing else" |

With Anthropic's API pages are read on their side, so the last four do not apply.

## Passing for vigia

| What they try | What stops it | Test |
|---|---|---|
| Escape sequences: clear the screen, write in the clipboard, hide text | What does not show is taken out before storing (`clip`), again when a client reads it (`plain_json`), and the terminal only gets vigia's own colors (`only_colors`) | "whatever the agent answers, what is kept shows and has limits" (generated), "the terminal only gets lines and colours" |
| Characters that turn the text around or do not show | `is_hidden` in `schema/text.blood` | "what does not show goes away and the rest stays" |
| An id with a letter of another alphabet | Ids and versions are ASCII: `ascii_name` | "what looks like a known name and is not does not pass for one" |
| A line, a heading or a button that looks like vigia's | The AI's words go in one line and say whose they are, and its fixes do not choose the text of their button | "what the AI wrote cannot pass for vigia in the terminal", "a brief tells the words of the AI from vigia's", "the report keeps the words of the AI out of its Markdown", "a command of the AI is told apart, whatever it calls it" |
| A link that seems to go somewhere else | Links are read as a browser does, and shown with their real host: `web_link` | "a link leads where it says", "a link says where it leads and only opens public pages" |
| A link that opens an app or a file | The app only opens public web pages | the same |
| Instructions for the next analysis, or in a description | They cannot get out of the input, and the prompt says they are data: `agent_input` | "what others wrote cannot leave its place in the input" |

## Making it look the other way

When a verdict only expires, vigia asks first whether anything happened since the analysis,
with few searches and little effort. It is cheaper to fool than an analysis: a page only has
to look as if nothing had happened.

| What they try | What stops it | Test |
|---|---|---|
| Changing a verdict through the recheck | It has no way to say it. All it can do is to keep the one there was, or lead to a whole analysis: `do_job` in `core/engine/jobs.blood` | "nothing new keeps the verdict and gives it more time", "any other answer leads to a whole analysis in the same run" |
| Keeping an old verdict for ever | After three in a row, or thirty days since the analysis, it is a whole one: `only_expired` in `core/planner.blood` | "a page that says that nothing changes is not believed for ever", "only a verdict that expired is rechecked, and not for ever" |
| Hiding a release or a vulnerability that is known | Those come from the package managers and the scanners, not from the AI, and any change in them means a whole analysis | "only a verdict that expired is rechecked, and not for ever" |
| A "no" out of nowhere, or about something else | It has to be about that component and cite a public web page. Anything unclear is not a "no": `News.nothing_new` in `core/agent/recheck.blood` | "any other answer leads to a whole analysis in the same run" |
| Hiding what one recheck missed from the next one | Each one looks since the analysis, not since the last recheck: `recheck_question` | "a recheck tells what the verdict was based on and since when" |

It is asked to the same provider in the same way as an analysis, so everything above applies
to it too. The app and the terminal say when a verdict was only confirmed, by whom and where
it looked.

## Wearing it out

| What they try | What stops it | Test |
|---|---|---|
| A huge, endless or deeply nested answer | Every text and list has a limit | "a huge or endless answer is refused or cut" |
| An answer that breaks the program | Each analysis is a process of its own | "whatever the text, reading an answer ends well" (generated), "an analysis that traps fails alone" |
| Requests to the service that are broken, too large or never end | Limits by route, and the socket is only for the user | the ones in `core/server/api_tests.blood`, "a socket is taken over only when nobody listens on it" |

## What is not covered

- **The verdict can be false.** Nothing can check it, and a page could make the AI say that
  all is well. What the scanners report is always shown apart, whatever the AI says of it.
  A verdict that asks to act needs a source ("answers about something else or without
  evidence are rejected"), but nothing checks what the source says.
- **A recheck can miss something, or be told that there is nothing.** Nobody checks that the
  pages it cites say so. What only the web knows can go unnoticed for 8 days with `watch` and
  `hold`, instead of 2, and for 28 with `upgrade_now`, `upgrade_ok` and `unknown`, instead of
  7. `clean` lasts 30 and is never rechecked. To have it all looked at every time, turn
  `agent.quick_recheck` off.
- **Advice can be bad.** How to fix something by hand is free text. It is marked as the AI's
  and that is all.
- **Email in other disguises.** The gate knows the usual ones. A model that is asked to make
  up another can get past it. With OpenCode there is no gate, because it is not told who the
  user is; what else its vendor adds was not looked into.
- **Public names that lead to the local network.** A name anyone registers can point to a
  local address, and a page can redirect there. Rules look at the name. It would have to
  speak HTTPS with a valid certificate for that name.
- **What each search says.** A page knows that somebody looked for it, and the search provider
  that somebody has that component. There is no defense and none is planned.
- **Older versions of Claude Code** may not know some of the variables that keep it quiet. This
  was checked with 2.1.358, against a stand-in for the API. Nothing tests it in each version.
- **Blood** is pre-alpha, and nobody has audited its TLS, its SQLite or its parsers.
