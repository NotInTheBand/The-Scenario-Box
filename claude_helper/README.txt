THE CLAUDE HELPER FOR THE SCENARIO BOX

With it, an AI program on your PC can do two things in The Scenario Box:
- work with you on the mission that is open in the editor,
- command in a running battle for you, in Gods Eye View.
It was made for Claude, and other programs that speak MCP can use it, too. Playing scenarios and building them by hand
work without it.

Don't put it into Defilade's mods folder. It isn't a mod.

THE CLAUDE APP
1. In the app, open Settings, Extensions, Advanced settings, Install Extension. (In newer versions of the app, Extensions
   is under "Desktop app", "Manage".)
2. Choose scenario-box.mcpb from this download. Once is enough.
   If its window just closes and nothing was added: rename scenario-box.mcpb to scenario-box.zip, unpack it into a folder
   that stays, and choose that folder with "Install Unpacked Extension" in the same place.

OTHER PROGRAMS
Install Node 18 or newer (nodejs.org), and unpack this download into a folder that stays. The program then has to start
this, with the full path to your folder:
    node "C:\your folder\server.js"
Add --battle behind it if you only want the commander. Smaller models do better with few tools.

- ChatGPT app for the desktop: Settings, MCP servers, Add server, STDIO. The command is node, the rest is an argument.
  ChatGPT in the browser or on a phone can't reach your PC.
- Codex:       codex mcp add scenario-box -- node "C:\your folder\server.js"
- Claude Code: claude mcp add scenario-box -- node "C:\your folder\server.js"
- Gemini CLI, LM Studio and others have a file for this (settings.json or mcp.json):
    {"mcpServers": {"scenario-box": {"command": "node", "args": ["C:\\your folder\\server.js"]}}}

IN THE EDITOR
Open your mission, press "Claude" at the top and turn it on. Then tell the program what you want.

IN A BATTLE
1. Open Gods Eye View, go to "Who's here" and press "Let an AI program command ..." at a side.
2. Say what you want from it, and press Start.
3. Tell the program: "Take command in my Defilade battle." If it asks before each step, allow the tools that begin with
   battle_ for good, or it stands still each time.
It goes on until you press Stop. When it falls silent, the game's own AI leads on. Each look at the battle uses up part
of your plan with the program's maker, or costs money there.

WITHOUT THIS HELPER
Programs that work in a folder, such as Claude Code or Codex, can also just open the folder that the editor or the
commander's sheet shows. It works, only a little slower.

WHAT IT DOES
It is a small program for Node, and server.js is all of it, readable as text. It writes the AI program's asks into the
Box's folders and reads the answers there. It opens no connection and starts no other program. What the AI program looks
at goes to its maker, like anything else you tell it. From a battle it hears no names, chat or Steam accounts of players.

In a battle it was tried once in the real game, with a made-up program in place of an AI, and with none of these
programs yet (December 2026).
Licence: GPL 3.0. Source: https://github.com/NotInTheBand/The-Scenario-Box
