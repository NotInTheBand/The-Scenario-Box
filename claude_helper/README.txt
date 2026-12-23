THE CLAUDE HELPER FOR THE SCENARIO BOX

With it, Claude can work on the mission that is open in The Scenario Box's editor. You only need it if you build
missions and want Claude's help. Playing scenarios and building them by hand work without it.

Don't put it into Defilade's mods folder. It isn't a mod.

THE CLAUDE APP
1. In the app, open Settings, Extensions, Advanced settings, Install Extension.
2. Choose scenario-box.mcpb from this download. Once is enough.
3. In the game, open your mission in the editor, press "Claude" at the top and turn it on.
4. Tell Claude what you want.

CLAUDE CODE
It works without this helper: open the folder that the editor shows under "Claude".
To give it the tools directly, install Node 18 or newer, copy server.js into that folder, and turn Claude off
and on again in the editor.

WHAT IT DOES
It is a small program for Node, and server.js is all of it, readable as text. It writes Claude's asks into the
editor's folder and reads the answers there. It opens no connection and starts no other program. What Claude looks
at goes to Claude, like anything else you tell it.

Tried outside the game only (December 2026).
Licence: GPL 3.0. Source: https://github.com/NotInTheBand/The-Scenario-Box
