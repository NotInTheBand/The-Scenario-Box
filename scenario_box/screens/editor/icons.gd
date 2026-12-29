extends RefCounted
## The signs of the editor's lists, steps and buttons, drawn from lines, so that they are sharp at every size and take on every
## colour. Each stands on a sheet of 24 by 24. No picture file is needed.
##
## One sign is a few strokes with ";" between them. The first letter says what follows:
##   M  a line from point to point: "M 3,5 8,9". With a "z" at the end it closes.
##   S  the same, but bent softly through its points.
##   R  a box: corner, size, and how round its corners are: "R 3,4 18,12 3".
##   C  a ring: middle and radius. E is the same with two radii, A a part of it: "A 12,13 8 180 360", in degrees.
##   D  a dot.
## A small "f" in front fills it, "t" fills it thinly, as a tint below the lines.

const SHEET := 24.0
const WIDE := 1.9                      # of a line, on the sheet

const SIGNS := {
	# --- What lies on the map
	"works": "tM 2,10 6.5,10 6.5,5.5 11.5,5.5 11.5,10 16,10 16,5.5 21.5,5.5 21.5,19 2,19z;M 2,10 6.5,10 6.5,5.5 11.5,5.5 11.5,10 16,10 16,5.5 21.5,5.5;M 2,19 21.5,19;M 6,14.5 8.5,14.5;M 13.5,14.5 17.5,14.5",
	"buildings": "tM 5,11 12,5 19,11 19,20 5,20z;M 2.5,12 12,4 21.5,12;M 5,10.5 5,20 19,20 19,10.5;M 10,20 10,14.5 14,14.5 14,20",
	"changes": "tM 4.5,9 8,6 9.5,11 12.5,9.5 14,14 17,13 19.5,17 19.5,20 4.5,20z;M 4.5,20 4.5,9 8,6 9.5,11 12.5,9.5 14,14 17,13 19.5,17 19.5,20;M 2,20 22,20;fD 17,7 1.2;fD 13,4.5 1.2;fD 20.5,10 1.2",
	"props": "tC 8.5,8.5 5.7;C 8.5,8.5 5.7;M 8.5,10 8.5,20.5;tR 14,13.5 7,7 0.8;R 14,13.5 7,7 0.8;M 14,17 21,17;M 2.5,20.5 11.5,20.5",
	"craters": "tS 6,9 8,14.5 12,16.8 16,14.5 18,9;M 2,9 6,9;S 6,9 8,14.5 12,16.8 16,14.5 18,9;M 18,9 22,9;fD 9,5 1.3;fD 13.5,3 1.3;fD 15.5,6.8 1.1;M 5,20.5 19,20.5",
	"country.towns": "tM 3,20 3,12.5 7.5,8.5 12,12.5 12,20z;M 3,20 3,12.5 7.5,8.5 12,12.5;tR 12,4 8.5,16 0.6;R 12,4 8.5,16 0.6;M 1.8,20 22.2,20;fD 16.2,8.2 1.1;fD 16.2,12 1.1;fD 16.2,15.8 1.1;M 7.5,20 7.5,16",
	"country.roads": "tM 8.5,3.5 15.5,3.5 21,20.5 3,20.5z;M 8.5,3.5 3,20.5;M 15.5,3.5 21,20.5;M 12,4.5 12,7;M 12,10.2 12,13;M 12,16.4 12,20",
	"country.rivers": "S 8.5,2.8 5,7.5 9,13.5 5.5,21;S 17,2.8 13.5,7.5 18.5,13.5 15.5,21;M 11.2,11.2 13.2,13.8;M 11,17 11.6,19.5",
	"country.lakes": "tS 2.5,11 7.5,5.5 15,5 21.5,10 20.5,17 13,19.8 5,18 2.5,11;S 2.5,11 7.5,5.5 15,5 21.5,10 20.5,17 13,19.8 5,18 2.5,11;S 7,12.6 9.5,11.4 12,12.6 14.5,13.8 17,12.6",
	"country.fords": "S 2,5.5 5.3,4 8.7,5.5 12,7 15.3,5.5 18.7,4 22,5.5;S 2,18.5 5.3,17 8.7,18.5 12,20 15.3,18.5 18.7,17 22,18.5;fE 4.5,12 2,1.5;fE 9.6,12 2,1.5;fE 14.7,12 2,1.5;fE 19.8,12 2,1.5",
	"country.woods": "tM 8.5,3 14.5,16 2.5,16z;M 8.5,3 5,9.3 6.6,9.3 2.5,16 14.5,16 10.4,9.3 12,9.3 8.5,3;M 8.5,16 8.5,20.5;M 15.2,8.5 16.6,6.3 19.6,11.5 18.4,11.5 21.8,17 17.5,17;M 17.8,17 17.8,20.5",
	"country.fields": "tR 3,4 18,16 1;R 3,4 18,16 1;M 3.5,12.5 12,4.5;M 4.5,19.5 20,4.8;M 12.4,19.5 20.5,12",
	"country.plateaus": "tM 5,18.5 7.5,7 16.5,7 19,18.5z;M 2,18.5 5,18.5 7.5,7 16.5,7 19,18.5 22,18.5;M 10.4,11 10,15;M 13.6,11 14,15",
	"country.hills": "tS 2,18.5 5,14 9,7.5 13,13 16,18.5;S 2,18.5 5,14.5 9,7 13,13.5 16.5,18.5;S 13.5,13.8 16.5,10.8 19.5,14.8 22,18.5;M 2,18.5 22,18.5",
	"country.starts": "M 6,21 6,3.5;tM 6,4.5 19.5,8.6 6,12.8z;M 6,4.5 19.5,8.6 6,12.8;M 3,21 9,21",

	# --- Buildings from the front, for their buttons
	"building.house": "tM 5,11 12,5 19,11 19,20 5,20z;M 3,12.5 12,4.5 21,12.5;M 5,10.8 5,20 19,20 19,10.8;fR 10.3,14.5 3.4,5.5 0;M 15.5,8 15.5,4.4",
	"building.farm": "tM 2.5,12 6,6.5 13.5,6.5 13.5,20 2.5,20z;M 1.2,12 5.4,6 14.5,6 17,12z;M 2.5,12 2.5,20 21.5,20 21.5,14.5 17,12;fR 8,15 3.2,5 0;R 4.2,14.4 1.8,2 0;fR 17,16 2.8,4 0;M 10.5,6 10.5,3.4",
	"building.barn": "tM 3,20 3,10.5 6.5,6.5 12,4 17.5,6.5 21,10.5 21,20z;M 3,20 3,10.5 6.5,6.5 12,4 17.5,6.5 21,10.5 21,20z;R 7.5,12 9,8 0;M 7.5,12 16.5,20;M 16.5,12 7.5,20",
	"building.church": "tM 9,20 9,11 12,5.5 15,11 15,20z;M 9,20 9,11 12,5.8 15,11 15,20;M 12,5.8 12,1.8;M 10.4,3.4 13.6,3.4;tR 15,14 7,6 0;M 15,13.6 20,13.6 22,16 22,20 2,20 2,16 4,13.6 9,13.6;fR 11,16 2,4 0",
	"building.block": "tR 3,4 18,16 0.3;R 3,4 18,16 0.3;fR 5.6,6.8 2.4,2.4 0;fR 10.8,6.8 2.4,2.4 0;fR 16,6.8 2.4,2.4 0;fR 5.6,11.2 2.4,2.4 0;fR 10.8,11.2 2.4,2.4 0;fR 16,11.2 2.4,2.4 0;fR 10.4,15.8 3.2,4.2 0",

	# --- What a mission is made of
	"groups": "tR 2.5,6 19,12.5 0.8;R 2.5,6 19,12.5 0.8;M 2.5,6 21.5,18.5;M 21.5,6 2.5,18.5",
	"areas": "tC 12,12 8.7;A 12,12 8.7 5 40;A 12,12 8.7 65 100;A 12,12 8.7 125 160;A 12,12 8.7 185 220;A 12,12 8.7 245 280;A 12,12 8.7 305 340;fD 12,12 1.8",
	"routes": "fD 5,19 2.2;S 5,19 11,17.5 9.5,11.5 13,7 18,6.2;M 14.4,2.8 19,6 15.4,10.2",
	"triggers": "tM 13.5,2.5 5,13.2 11,13.2 9.8,21.5 19,10 12.6,10z;M 13.5,2.5 5,13.2 11,13.2 9.8,21.5 19,10 12.6,10z",
	"people": "tC 12,8 4.2;C 12,8 4.2;tS 4,20.5 5.5,16.3 9,14.8 15,14.8 18.5,16.3 20,20.5;S 4,20.5 5.5,16.3 9,14.8 15,14.8 18.5,16.3 20,20.5;M 4,20.5 20,20.5",
	"posts": "tM 12,2.8 19.5,5.5 19.5,11 18,15.5 12,21.2 6,15.5 4.5,11 4.5,5.5z;M 12,2.8 19.5,5.5 19.5,11 18,15.5 12,21.2 6,15.5 4.5,11 4.5,5.5z;M 12,7.8 13.2,10.6 16,10.8 13.9,12.7 14.6,15.6 12,14 9.4,15.6 10.1,12.7 8,10.8 10.8,10.6z",
	"talks": "tR 2.5,4 19,12.5 3;M 7,16.5 5.5,16.5 3.4,15.6 2.5,13.5 2.5,7 3.4,4.9 5.5,4 18.5,4 20.6,4.9 21.5,7 21.5,13.5 20.6,15.6 18.5,16.5 12.5,16.5 7,21z;M 7,8.6 17,8.6;M 7,12.2 13.5,12.2",
	"music": "tC 7,17.5 2.9;C 7,17.5 2.9;tC 16.8,15.5 2.9;C 16.8,15.5 2.9;M 9.9,17.5 9.9,5.8 19.7,3.6 19.7,15.5;M 9.9,9.8 19.7,7.6",
	"goals": "tC 12,12 9;C 12,12 9;C 12,12 4.9;fD 12,12 1.7",
	"values": "tR 2.5,4 19,7 3.5;R 2.5,4 19,7 3.5;fD 17.8,7.5 2.1;R 2.5,13.5 19,7 3.5;fD 6.2,17 2.1",
	"seats": "tA 12,13.5 8 180 360;A 12,13.5 8 180 360;M 2,13.5 22,13.5;S 6,14 6.8,17.8 12,21 17.2,17.8 18,14;M 12,5.5 12,9",
	"unit_types": "tR 2.5,9 14,9.5 0.8;R 2.5,9 14,9.5 0.8;M 2.5,18.5 16.5,9;M 19,3 19,9;M 16,6 22,6",
	"briefing": "tR 4.5,4.5 15,16.5 1.6;R 4.5,4.5 15,16.5 1.6;fR 8.5,2.6 7,4 1;M 8,11 16,11;M 8,14.4 16,14.4;M 8,17.6 12.5,17.6",
	"endings": "M 5,21.5 5,3;R 5,3.8 15,10.5 0.3;fR 5,3.8 5,5.25 0;fR 15,3.8 5,5.25 0;fR 10,9.05 5,5.25 0",
	"achievements": "tC 12,9 6.5;C 12,9 6.5;M 8,14.2 6.5,21.5 12,18.4 17.5,21.5 16,14.2;fD 12,9 2.2",
	"difficulty": "tA 12,16.5 9.5 180 360;A 12,16.5 9.5 180 360;M 2.5,16.5 5,16.5;M 19,16.5 21.5,16.5;M 12,7 12,9;M 12,16.5 16.4,11.4;fD 12,16.5 1.9",
	"limits": "tM 2,12 7,6.4 12,4.8 17,6.4 22,12 17,17.6 12,19.2 7,17.6z;M 2,12 7,6.4 12,4.8 17,6.4 22,12 17,17.6 12,19.2 7,17.6z;C 12,12 3.4;fD 12,12 1.2",
	"campaign": "tC 5.2,18 2.9;C 5.2,18 2.9;tC 12,6 2.9;C 12,6 2.9;tC 18.8,18 2.9;C 18.8,18 2.9;M 6.8,15.2 10.4,8.8;M 13.6,8.8 17.2,15.2",

	# --- What a trigger waits for and does
	"clock": "tC 12,12 9;C 12,12 9;M 12,6.5 12,12 15.8,14.2",
	"countdown": "tC 12,13.4 7.8;C 12,13.4 7.8;M 12,9 12,13.4;M 9.4,2.6 14.6,2.6;M 12,2.6 12,5.6;M 18,6 19.6,7.6",
	"enter": "tC 14.5,12 7;A 14.5,12 7 215 505;M 2,12 14,12;M 10.4,8.2 14.2,12 10.4,15.8",
	"send": "tR 11.5,6 10,12.5 0.8;M 11.5,8.6 11.5,6 21.5,6 21.5,18.5 11.5,18.5 11.5,16;M 2,12.3 15.5,12.3;M 11.8,8.6 15.7,12.3 11.8,16",
	"order": "tR 2.5,9 9,6.5 0.6;R 2.5,9 9,6.5 0.6;M 14.5,12.2 21.5,12.2;M 17.8,8.4 21.6,12.2 17.8,16",
	"hand_over": "tC 7,7.5 3.2;C 7,7.5 3.2;S 2,18.5 3.4,14.6 7,13.6 10.6,14.6 12,18.5;M 14.5,8 21.5,8;M 18.6,5 21.6,8 18.6,11;M 21.5,16.5 14.5,16.5;M 17.4,13.5 14.4,16.5 17.4,19.5",
	"gone": "R 2.5,6 19,12.5 0.8;M 8.5,8.8 15.5,15.8;M 15.5,8.8 8.5,15.8",
	"strength": "tR 2.5,14 19,5 0.8;R 2.5,14 19,5 0.8;fR 2.5,14 9.5,5 0.6;C 6.5,8 2.1;C 12,8 2.1;C 17.5,8 2.1",
	"arrived": "tM 12,21.5 6.4,13.6 5.2,9.5 7,5 12,2.8 17,5 18.8,9.5 17.6,13.6z;S 12,21.5 6.4,13.6 5.2,9.5 7,5 12,2.8 17,5 18.8,9.5 17.6,13.6 12,21.5;M 9,9.4 11.3,11.7 15.2,7.6",
	"notices": "tS 1.8,12 6,7.2 12,5.2 18,7.2 22.2,12 18,16.8 12,18.8 6,16.8 1.8,12;S 1.8,12 6,7.2 12,5.2 18,7.2 22.2,12 18,16.8 12,18.8 6,16.8 1.8,12;fD 12,12 3",
	"fire": "tM 12,2.5 14.4,8.4 20.6,6.2 17.4,12 21.5,16.2 15.6,16 13.6,21.5 11,16.6 5,19.5 7,13.6 2.5,10.4 8.6,9.6z;M 12,2.5 14.4,8.4 20.6,6.2 17.4,12 21.5,16.2 15.6,16 13.6,21.5 11,16.6 5,19.5 7,13.6 2.5,10.4 8.6,9.6z",
	"charge": "tR 2.5,11 14,9.5 1;R 2.5,11 14,9.5 1;M 7.2,11 7.2,20.5;M 11.8,11 11.8,20.5;S 9.5,11 10.4,6.6 13.6,5.6 16.6,7.4;M 19.4,2.6 19.4,5.4;M 21.8,7.6 19.6,7.6;M 16.4,3.4 17.4,5",
	"smoke": "tS 7,18.6 3,16.4 3.6,11.4 8,9.8 11,6 16.4,5.6 20.4,9 20.8,14.4 17.4,18.6;S 7,18.6 3,16.4 3.6,11.4 8,9.8 11,6 16.4,5.6 20.4,9 20.8,14.4 17.4,18.6;M 7,18.6 17.4,18.6",
	"mines": "tR 3,12.5 18,6 2.4;R 3,12.5 18,6 2.4;fR 8,8.4 8,3.2 1;M 12,8 12,5;M 6,5.6 4.4,3.6;M 18,5.6 19.6,3.6",
	"wounded": "tR 3.5,3.5 17,17 3;R 3.5,3.5 17,17 3;fR 10.2,7 3.6,10 0.4;fR 7,10.2 10,3.6 0.4",
	"ammunition": "tM 5,9 7,4.4 9,9 9,20 5,20z;M 5,9 7,4.4 9,9 9,20 5,20z;M 5,16.6 9,16.6;tM 14.6,9 16.6,4.4 18.6,9 18.6,20 14.6,20z;M 14.6,9 16.6,4.4 18.6,9 18.6,20 14.6,20z;M 14.6,16.6 18.6,16.6",
	"shield": "tM 12,2.8 19.5,5.5 19.5,11 18,15.5 12,21.2 6,15.5 4.5,11 4.5,5.5z;M 12,2.8 19.5,5.5 19.5,11 18,15.5 12,21.2 6,15.5 4.5,11 4.5,5.5z",
	"surrender": "M 5.5,21.5 5.5,2.8;S 5.5,4 9,3 13,5 17,6 20.5,5;S 5.5,13.4 9,12.4 13,14.4 17,15.4 20.5,14.4;M 20.5,5 20.5,14.4",
	"choice": "tR 3,3.5 18,7 1.6;R 3,3.5 18,7 1.6;R 3,13.5 18,7 1.6;fD 7,7 1.7;C 7,17 1.4;M 11,7 17,7;M 11,17 17,17",
	"branch": "M 3,12 8,12;S 8,12 11,11 12.5,7.5 15.5,6 20.5,6;S 8,12 11,13 12.5,16.5 15.5,18 20.5,18;M 17.6,3 20.6,6 17.6,9;M 17.6,15 20.6,18 17.6,21",
	"again": "A 12,12 8 200 340;A 12,12 8 20 160;M 20.4,4.6 19.8,9.6 14.8,9;M 3.6,19.4 4.2,14.4 9.2,15",
	"dice": "tR 4,4 16,16 3;R 4,4 16,16 3;fD 8.4,8.4 1.5;fD 15.6,8.4 1.5;fD 12,12 1.5;fD 8.4,15.6 1.5;fD 15.6,15.6 1.5",
	"stop": "tR 5,5 14,14 1.6;R 5,5 14,14 1.6",
	"look": "tC 10.5,10.5 6.8;C 10.5,10.5 6.8;M 15.6,15.6 21,21",
	"words": "tR 2.5,5 19,14 1.6;R 2.5,5 19,14 1.6;M 6.5,10 17.5,10;M 6.5,14 13,14",
	"goal_done": "tC 12,12 9;C 12,12 9;M 7.8,12.4 10.9,15.4 16.4,8.9",
	"goal_failed": "tC 12,12 9;C 12,12 9;M 8.6,8.6 15.4,15.4;M 15.4,8.6 8.6,15.4",
	"own": "tR 3,3 8,8 1;R 3,3 8,8 1;R 13,3 8,8 1;R 3,13 8,8 1;M 17,13.5 17,20.5;M 13.5,17 20.5,17",
	"note": "M 4,4 20,4 20,14.5 14.5,20 4,20z;M 14.5,20 14.5,14.5 20,14.5;M 8,9 16,9;M 8,12.5 11.5,12.5",
	"both": "tC 9,12 6.2;C 9,12 6.2;tC 15,12 6.2;C 15,12 6.2",
	"not": "C 12,12 9;M 5.8,5.8 18.2,18.2",

	# --- Buttons. They go by the names that the window has for them
	"lock": "tR 4.5,10.5 15,10.5 1.8;R 4.5,10.5 15,10.5 1.8;M 7.8,10.5 7.8,7.4;A 12,7.4 4.2 180 360;M 16.2,7.4 16.2,10.5;fD 12,15.7 1.6",
	"lock_open": "R 4.5,10.5 15,10.5 1.8;M 7.8,10.5 7.8,6.6;A 12,6.6 4.2 180 350",
	"eye": "S 1.8,12 6,7.2 12,5.2 18,7.2 22.2,12 18,16.8 12,18.8 6,16.8 1.8,12;fD 12,12 3",
	"eye_off": "S 1.8,12 6,7.2 12,5.2 18,7.2 22.2,12 18,16.8 12,18.8 6,16.8 1.8,12;M 4.5,20 19.5,4",
	"undo": "M 7.5,4 3.2,8.3 7.5,12.6;S 3.6,8.3 10,8.3 14.5,8.3 19,10.4 20.6,14 19,17.8 14.5,19.8 9,19.8",
	"redo": "M 16.5,4 20.8,8.3 16.5,12.6;S 20.4,8.3 14,8.3 9.5,8.3 5,10.4 3.4,14 5,17.8 9.5,19.8 15,19.8",
	"trash": "M 3.5,6.5 20.5,6.5;M 9,6.5 9.6,3.5 14.4,3.5 15,6.5;tM 5.6,6.5 6.8,20.5 17.2,20.5 18.4,6.5z;M 5.6,6.5 6.8,20.5 17.2,20.5 18.4,6.5;M 10,10.5 10.4,16.8;M 14,10.5 13.6,16.8",
	"copy": "tR 8.5,8.5 12.5,12.5 1.6;R 8.5,8.5 12.5,12.5 1.6;M 5.4,15.5 3,15.5 3,3 15.5,3 15.5,5.4",
	"edit": "tM 4,20 5,15.6 16,4.6 19.4,8 8.4,19z;M 4,20 5,15.6 16,4.6 19.4,8 8.4,19z;M 13.4,7.2 16.8,10.6",
	"warn": "tM 12,3 22,20.5 2,20.5z;M 12,3 22,20.5 2,20.5z;M 12,9.5 12,14.5;fD 12,17.5 1.2",
	"good": "tC 12,12 9.2;C 12,12 9.2;M 7.6,12.4 10.8,15.5 16.5,8.8",
	"open": "C 12,12 9.2",
	"turn": "A 12,12.4 8 -25 268;M 8.8,1 12.4,4.4 8.8,7.8",
	"sound": "tM 3,9 7,9 12,4.4 12,19.6 7,15 3,15z;M 3,9 7,9 12,4.4 12,19.6 7,15 3,15z;A 12.4,12 4.2 -45 45;A 12.4,12 8.2 -45 45",
	"radio": "tR 4,8.6 20,18.6 1.5;R 4,8.6 20,18.6 1.5;M 7,8.6 16.4,3.8;C 9,13.6 2.3;M 13.8,12 17.4,12;M 13.8,15.2 17.4,15.2",
	"play": "fM 7,4.2 20,12 7,19.8z;M 7,4.2 20,12 7,19.8z",
	"fit": "M 3,8.5 3,3 8.5,3;M 15.5,3 21,3 21,8.5;M 21,15.5 21,21 15.5,21;M 8.5,21 3,21 3,15.5",
	"pan": "M 12,3 12,21;M 3,12 21,12;M 9.4,5.4 12,2.8 14.6,5.4;M 9.4,18.6 12,21.2 14.6,18.6;M 5.4,9.4 2.8,12 5.4,14.6;M 18.6,9.4 21.2,12 18.6,14.6",
	"plus": "M 12,4.5 12,19.5;M 4.5,12 19.5,12",
	"minus": "M 4.5,12 19.5,12",
	"cross": "M 6,6 18,18;M 18,6 6,18",
	"left": "M 14.6,6 8.6,12 14.6,18",
	"right": "M 9.4,6 15.4,12 9.4,18",
	"up": "M 6,14.8 12,8.8 18,14.8",
	"down": "M 6,9.2 12,15.2 18,9.2",
}

## Which sign goes before a condition or step. A word that isn't here has the sign of its heading, `HEADINGS`.
const WORDS := {
	"steps": {"wait": "clock", "wait_until": "clock", "music": "music", "next_track": "music", "music_loudness": "music", "radio_widget": "radio", "sound": "sound", "stop_sound": "stop", "event": "triggers", "cancel": "stop", "stage": "campaign", "expect": "clock", "end": "endings",
		"if": "branch", "repeat": "again", "each": "again", "while": "again", "return": "stop", "break": "stop", "aside": "branch", "talk": "talks", "card": "words", "mark": "arrived",
		"look": "look", "explode": "fire", "fire": "fire", "collapse": "changes", "lay_mines": "mines", "smoke": "smoke", "show": "eye", "hide": "eye_off", "send": "send", "order": "order",
		"owner": "hand_over", "may_lead": "hand_over", "put": "arrived", "remove": "gone", "kill": "gone", "warn": "notices", "protect": "shield", "resupply": "ammunition", "revive": "wounded",
		"surrender": "surrender", "start": "goals", "finish": "goal_done", "fail": "goal_failed", "drop": "goal_failed", "countdown": "countdown", "award": "achievements", "use": "own",
		"nearest": "look", "pick": "dice", "pick_place": "dice", "resume": "order"},
	"conditions": {"after": "clock", "enters": "enter", "holds": "country.starts", "ruined": "changes", "gone": "gone", "half": "strength", "alive": "strength", "men": "strength", "vehicles": "strength",
		"arrived": "arrived", "gave_up": "surrender", "notices": "notices", "shot_at": "fire", "hears": "sound", "warned": "notices", "low_ammo": "ammunition", "dead": "gone", "wounded": "wounded",
		"captured": "surrender", "vacant": "posts", "held": "posts", "played": "seats", "called": "choice", "players": "seats", "started": "goals", "done": "goal_done", "failed": "goal_failed",
		"said": "talks", "ran_out": "countdown", "chance": "dice", "not": "not", "all": "both", "any": "both"},
}
## Of the ready-made triggers (ready.gd), and of the goals that are offered.
const READY := {"waves": "again", "ambush": "eye_off", "alarm": "notices", "help": "shield", "chance": "dice", "call_in": "choice", "shells": "fire", "smoke": "smoke", "clock": "countdown",
	"rescue": "people", "charge": "charge", "exit": "enter", "all_gone": "gone", "opening": "talks", "question": "choice", "fight_music": "music", "warning": "sound"}
const GOALS := {"take": "country.starts", "hold": "shield", "reach": "arrived", "destroy": "gone", "keep_alive": "groups", "survive": "clock", "story": "triggers"}
const HEADINGS := {"On the way": "clock", "People speak": "talks", "On the map": "areas", "Groups": "groups", "Goals": "goals", "Switches": "values", "Your own steps": "own", "Time": "clock",
	"Places": "areas", "People": "people", "Players": "seats", "Talks": "talks", "Together": "both"}

var look: RefCounted
var _read := {}                        # a sign -> its strokes: [points, closed, "" or "f" or "t"]


## Are they wanted? They go with the drawn pictures: without those the editor looks as it did before there were any.
func on() -> bool:
	return look != null and look.art and look.art_home != ""


func has(sign: String) -> bool:
	return SIGNS.has(sign)


## The sign for a condition or step. `part` is "conditions" or "steps", `under` its heading in words.json.
func for_word(part: String, word: String, under := "") -> String:
	return WORDS.get(part, {}).get(word, HEADINGS.get(under, "own" if part == "steps" else "clock"))


## Draws one into a square of `size` pixels. `tint` is how strong the thin filling is; 0 leaves only lines.
func draw(on: CanvasItem, sign: String, at: Vector2, size: float, colour: Color, tint := 0.2) -> void:
	if not SIGNS.has(sign):
		return
	if not _read.has(sign):
		_read[sign] = _strokes(SIGNS[sign])
	var s := size / SHEET
	# A line under a pixel and a third turns grey.
	var wide := maxf(WIDE * s, 1.35)
	var put := Transform2D(0.0, Vector2(s, s), 0.0, at)
	for stroke in _read[sign]:
		var line: PackedVector2Array = put * (stroke[0] as PackedVector2Array)
		if stroke[2] == "t":
			if tint > 0.0:
				on.draw_colored_polygon(line, Color(colour, colour.a * tint))
			continue
		if stroke[2] == "f":
			on.draw_colored_polygon(line, colour)
			line.append(line[0])
			on.draw_polyline(line, colour, 0.8, true)              # only to smooth its edge
			continue
		if stroke[1]:
			line.append(line[0])
		on.draw_polyline(line, colour, wide, true)
		# Round ends. A colour that lets something through would show them twice.
		if not stroke[1] and colour.a >= 0.99:
			for end in [line[0], line[-1]]:
				on.draw_circle(end, wide * 0.5, colour, true, -1.0, true)


static func _strokes(text: String) -> Array:
	var out := []
	for part in text.split(";", false):
		var fill := part[0] if part[0] in ["f", "t"] else ""
		part = part.trim_prefix(fill)
		var closed := part.ends_with("z")
		var words := part.trim_suffix("z").substr(1).split(" ", false)
		var points := PackedVector2Array()
		var numbers := []
		for word in words:
			if word.contains(","):
				points.append(Vector2(float(word.get_slice(",", 0)), float(word.get_slice(",", 1))))
			else:
				numbers.append(float(word))
		match part[0]:
			"S": points = _soft(points)
			"R":
				points = _box(points[0], points[1], numbers[0])
				closed = true
			"C", "D":
				points = _ring(points[0], Vector2.ONE * numbers[0], 0.0, 360.0)
				closed = true
			"E":
				points = _ring(points[0], points[1], 0.0, 360.0)
				closed = true
			"A": points = _ring(points[0], Vector2.ONE * numbers[0], numbers[1], numbers[2])
		if points.size() > 3 and points[0].is_equal_approx(points[-1]):
			points.remove_at(points.size() - 1)
			closed = true
		out.append([points, closed, fill])
	return out


static func _ring(middle: Vector2, r: Vector2, from: float, to: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var whole := to - from >= 360.0
	var count := maxi(3, ceili((to - from) / 12.0))
	for i in count if whole else count + 1:
		var way := deg_to_rad(lerpf(from, to, float(i) / count))
		out.append(middle + Vector2(cos(way), sin(way)) * r)
	return out


static func _box(at: Vector2, size: Vector2, r: float) -> PackedVector2Array:
	if r <= 0.0:
		return PackedVector2Array([at, at + Vector2(size.x, 0), at + size, at + Vector2(0, size.y)])
	var out := PackedVector2Array()
	for one in [[Vector2(size.x - r, r), -90.0], [size - Vector2(r, r), 0.0], [Vector2(r, size.y - r), 90.0], [Vector2(r, r), 180.0]]:
		for i in 5:
			var way := deg_to_rad(one[1] + i * 22.5)
			out.append(at + one[0] + Vector2(cos(way), sin(way)) * r)
	return out


# Through all of its points, without corners.
static func _soft(points: PackedVector2Array) -> PackedVector2Array:
	var round_it := points.size() > 3 and points[0].is_equal_approx(points[-1])
	var last := points.size() - 1
	var out := PackedVector2Array()
	for i in last:
		var before := points[i - 1] if i > 0 else (points[last - 1] if round_it else points[0])
		var after := points[i + 2] if i + 2 <= last else (points[1] if round_it else points[last])
		for k in 6:
			out.append(points[i].cubic_interpolate(points[i + 1], before, after, k / 6.0))
	out.append(points[last])
	return out
