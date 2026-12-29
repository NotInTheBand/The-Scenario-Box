The Scenario Box 0.1.0 for Defilade
===================================

Make your own missions for Defilade, play them, and share them with others.
An unofficial community project, not made by the developer of Defilade.

+----------------------------------------------------------------------------------------------------------+
| THE SCENARIO BOX NEEDS DEFILADE - RADIO AND DISMOUNT.                                                    |
| Radio plays all of its sound: music, voices and the custom sounds in missions.                           |
| Dismount shows who sits in your vehicles and lets men out one by one, in missions that use it.           |
|                                                                                                          |
| You don't need our mod manager for either. It's only needed to add your own songs to the radio.          |
|                                                                                                          |
| Test copies from before Radio is out still play their sound themselves and don't need it.                |
| Without Dismount you can still play everything. Men get out by the game's own keys.                      |
+----------------------------------------------------------------------------------------------------------+

THIS IS AN EARLY VERSION. Parts of it were only tried outside the game so far.
Playing together is EXPERIMENTAL. It was never tried with a second person, so a match may not start, may differ
between you, or may break off. If something goes wrong, leave through the pause menu. You can switch playing together
off in Options. Everything alone works as before.
If you got it from somewhere other than https://github.com/NotInTheBand/The-Scenario-Box or a page that is linked there,
it isn't from us.


Install
-------
1. Install Defilade Script Extender (DefiladeSE): https://www.nexusmods.com/defilade/mods/3
2. Install Defilade - Radio and Dismount, our own mods, the same way as this one.
3. Copy the folder "scenario_box" from this download into the "mods" folder beside Defilade.exe.
   Inside of it has to be mod.json, not another folder called scenario_box.
   To find that folder: in Steam, right-click Defilade, then Manage, then Browse local files.
4. Start the game. The main menu has a new button, "Scenarios".

With our mod manager, Defilade Mod Management, add this .zip there instead of step 3 and turn it on: new mods start
turned off.

No "Scenarios" button in the main menu? Then DefiladeSE isn't installed, the folder "scenario_box" isn't directly in
"mods", or the mod is turned off.

To update, delete the old "scenario_box" folder first, then copy the new one.
Your own scenarios and your progress are kept elsewhere and stay.

To remove it, delete the folder. The game's own files are never changed.


Make a mission
--------------
In the game, choose "Scenarios", then "Build your own". A guided first mission shows the way, and F1 opens the guide.
"Play it" tries your mission at once and brings you back to the editor. "Publish" makes a mod of it: one .zip for a
friend or for Nexus Mods, with the text for its page. You do the upload yourself.

The missions that come with this download are Demo Missions. They show what can be built, and you can open a copy of
each in the editor to see how it was made. The missions to come are yours.


Scenarios from others
---------------------
In the game, choose "Scenarios", then "Add a scenario", and pick the .zip you downloaded, or drop it onto the window.
You update and remove it there, too. Our mod manager, Defilade Mod Management, can install the same .zip as a mod.
Or unpack it and copy its folder into "mods", beside scenario_box.
It holds only text, sounds and pictures. If one comes with other files, such as .gd or .dll, it is more than a
scenario: only use it if you trust who made it.


Where your things are
---------------------
Windows: %APPDATA%\Godot\app_userdata\Defilade\scenario_box
"added" holds the scenarios you added in the game, "mine" those you built, and "shared" the files you made to share.
Copy "mine" somewhere safe now and then.


When something goes wrong
-------------------------
After an update of Defilade, parts may stop working until The Scenario Box gets an update, too.
On the Scenarios page, press Options, then "Copy report", and paste it into your message. It has versions, your mods
and what The Scenario Box did last. Nothing is sent by itself, and you can read it before you send it.
Tell us at https://github.com/NotInTheBand/The-Scenario-Box/issues


Licence
-------
GNU General Public License 3.0, see LICENSE. No warranty. Scenarios you write are yours.
The tables for unpacking .m4a recordings come from FFmpeg (https://ffmpeg.org), Copyright (c) 2005-2006 Oded Shimon and
2006-2007 Maxim Gavrilov, LGPL 2.1 or later.
