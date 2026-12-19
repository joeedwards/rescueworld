# Adoptar.io solo story

Tone for every scene and line: bright, cartoon, and rescue. Sunny flat colors, the same mint, cream, and ink as the menus. Pets bounce. Shops wear too many price tags. Nobody is scared, hurt, or left behind on screen. The Breeder Tycoon is a loud salesman in a shiny blazer, not a threat with teeth.

Lines are on-screen speech bubbles and subtitles. This document adds no audio files.

The player has no fixed name. The van uses the color they already picked. The foundation sign uses their nickname, or the words "Our Foundation" when the nickname is empty.

## What round 1 already is

Round 1 is the live solo match. Keep it. The scenes below play around it.

Source of that match: `godot/server/world.gd`, continuing the boss ending in `server/src/game/World.ts`.

The player drives a rescue van. They pick up strays and adopt them out for Rescue Tokens. They build a shelter. Breeder camps arrive in waves, grow, and can become mills. Mills can merge into a Pet Mall. Helper vans can shut camps down when that solo option is on.

The match is lost if outdoor strays go over 2,000. A 40-minute cap can also end it.

Boss mode starts only when all of these are true: at least one shelter exists, outdoor strays are 0, no breeder camps remain, and no breeder mills remain. The PetMall appears at the map center. Five mills stand around it:

| Mill | Pets |
| --- | --- |
| Horse Stable | 5 |
| Cat Boutique | 6 |
| Dog Depot | 6 |
| Bird Barn | 5 |
| Rabbit Hutch | 5 |

The player buys bowls, water, carrots, apples, chicken, seeds, and treats, then submits a meal at each mill. The Breeder Tycoon walks the circle. If he catches the van at a mill, half the prepared ingredients are lost. If he finishes a rebuild, a cleared mill comes back. On medium the boss clock is 3 minutes (easy ×1.4, hard ×0.8).

Clearing all five mills ends the match. The live announcement is:

> VICTORY! All pets rescued from the PetMall! Bonus: 100 RT + 1 Karma Point!

That full clear is the only result that continues this story. A stray overflow, the time cap, a boss timeout with mills still open, and the line "You lost the boss!" all stay on the existing match-end screen. They do not play the bridge and they do not start level 2.

## People

- **You.** A pet-loving person with a job, a calendar, and a van. Last week a foster dog named Pip went to a forever home in another town. The apartment is quiet. The open squares on the calendar go to strays. The dream is a foundation with your own door.
- **Pip.** A small scruffy tan dog with one floppy ear. Pip appears only as a fridge photo and a paper star. Pip is happy in the photo. The goodbye was the good kind.
- **Nell.** The adoption-center clerk. A round cartoon bird in a mint vest. She talks fast and cheers when a name tag goes on a collar.
- **The Breeder Tycoon.** The same boss from the PetMall. Shiny blazer, a crown made of price tags, a megaphone. He calls pets "inventory." He loses receipts, bonks his own foot, and leaves in a huff.

---

## 1. Opening scene

Play this when a new solo game starts, before the van appears on the round 1 map. A resumed solo match goes back into that match and skips this scene.

### Skip

A button labeled **Skip** sits in the top-right corner from the first frame to the last. It uses the same mint button style as the menus. Click, tap, or Esc activates it. Skip hides the scene immediately and starts round 1 at the normal solo spawn. There is no confirm dialog and no story summary. If the scene plays to the end, the handoff is the same.

### Runtime

32 seconds. Then the neighborhood map fades in with the van at the normal spawn, and round 1 plays exactly as it does today.

### What plays

**0:00–0:06. The kitchen.**
A small cartoon apartment, morning light, flat colors. A wall calendar has work blocks in ink and one open square that says VAN. On the fridge is a photo of Pip, tongue out, with a paper star stuck on the corner. A sticky note under the photo reads "Someday: our own foundation." You are seen from the side, simple shapes, bright shirt, holding a mug. You look at the photo and smile.

Bubble, you: "Pip's couch is empty. He left for a good home."

**0:06–0:14. The choice.**
You set the mug down, tap the paper star once, and take keys off a hook. A lunch bag sits by the door. The calendar square gets a mint checkmark.

Bubble, you: "Somebody else is still waiting. I can give them this hour."

**0:14–0:24. The van.**
Cut to the van in a sunny lot, doors open, your chosen color on the paint. You climb in. The same paper star is stuck on the visor. The neighborhood from the live map sits ahead: green adoption circle, wide streets, a few strays already bouncing in the distance. No breeders yet. The shot is wide and cheerful.

Bubble, you: "Strays first. Camps if they show up. One day that sticky note gets a real door."

**0:24–0:32. Roll out.**
The van pulls forward. The star flutters. The picture fades to the live solo match as the engine note of the existing match music comes up. No new track.

Bubble, you: "Clock's in. Let's go."

Round 1 then runs unchanged through the camps, the mills, and the PetMall.

---

## 2. After the PetMall

Play this bridge only after the full clear, once the victory announcement has been shown. The five mills are empty: Horse Stable, Cat Boutique, Dog Depot, Bird Barn, and Rabbit Hutch. Those pets are safe.

### Skip

The same **Skip** button is in the top-right. Skip, or Esc, drops the player straight into level 2. Playing to the end does the same.

### Runtime

24 seconds.

### What plays

**0:00–0:08. The mall lot.**
The PetMall sign is dark. Price tags drift like confetti. Pets from the five shops hop in a happy line toward your shelter, which already stands because round 1 cannot reach the boss without one. The shelter sign is your name in marker, a little crooked. Nell the bird fluffs her vest at the green adoption circle.

Bubble, Nell: "All five shops. Every pet has a bowl that isn't a price tag."

**0:08–0:16. The quiet.**
You lean on the van. The star is still on the visor. The shelter yard is full and bright, and the sign is still marker, not a foundation.

Bubble, you: "This hour did what it could. The door on the sticky note is still someday."

**0:16–0:24. The flyer.**
A shiny flyer sticks to the windshield with a cartoon *pap*. It reads "PETMALL OUTLET. ONE DAY ONLY." Nell peels it off, reads it, and points the other way, toward a park full of balloons.

Bubble, Nell: "He lost the mall. He did not lose his megaphone. First the parkway. Families are waiting, and it is still Saturday."

Bubble, you: "I blocked the afternoon. Point me at the tent."

Level 2 starts.

---

## Level 2 — Saturday on the Parkway

### Where it picks up

The same Saturday, minutes after the PetMall win. The mall pets are in your shelter yard. Nell has a fair tent up on the parkway, and three leftover striped vans are still circling. You gave the afternoon. The marker sign at home can wait until the path is clear.

### What the player sees at the start

A new, brighter map: a park loop, a pond, snack stands, and balloons. Your round 1 shelter is already built at the south edge, yard full, sign still in marker. The van starts parked beside it. Twelve strays bounce on the paths. Three striped breeder vans drive the loop. They are loud and silly, with bow-tie hood ornaments. A mint tent at the north end reads ADOPTION FAIR. A corner clock reads "Saturday left" and starts at 3:00 on medium.

### Goal

Get every stray on the parkway into the fair tent, and shut down all three vans, before the Saturday clock hits zero.

### How it is won

The tent raises a flag that says ALL BOOKED. That happens when outdoor strays on this map are 0 and all three vans are shut down. Pull alongside a van and it stops. Shutting it down uses the same camp-shutdown play as round 1. The pets in that van hop out happy and count as strays to deliver. Deliver pets by driving them into the fair tent.

### How it is lost

- The Saturday clock reaches 0 while any stray is still outside or any van is still running. Nell folds the tent.
- A van that is ignored for 45 seconds plants a mill on the path. The mill appearing ends the level. The fair will not stay open beside a mill.
- Outdoor strays reach 80. The tent cannot hold the path.

Any loss shows the loss lines, then a retry of this level. The PetMall win stays won. The run does not jump ahead to level 3.

### What is new compared with round 1

- The clock runs from the first second. It is your afternoon, not a boss timer after a clear.
- Breeders are three moving vans. They do not wave-spawn and they do not climb toward level 20.
- The fair tent is the win drop-off. Rescue Tokens and a shopping list are not the goal.
- The shelter is already standing. It is the yard you leave from, not a 250 RT purchase.
- There is no PetMall, no five mills, no ingredient meals, and no tycoon on the map.
- The stray cap is 80, and a planted mill ends the level on the spot.

Clocks in this document are medium. Easy multiplies them by 1.4. Hard multiplies them by 0.8. The same solo difficulty chosen for round 1 carries forward. Helper vans may pick up strays. They cannot raise the ALL BOOKED flag. The last delivery is yours.

### Lines before the level

Shown as bubbles while the map is visible and the van is parked. About 8 seconds. Then the clock starts.

Nell: "The mall pets are safe. The parkway is not. Three striped vans are still circling."

Nell: "The fair tent stays up until the Saturday clock runs out."

You: "I can give it the afternoon."

### Lines after a win

Nell: "All booked! Listen to that. Every one of them has a name tag."

You: "Pip would have liked the balloons."

Nell: "Keep a evening free. Someone's flyer is still on your dash."

The outlet flyer stays on the dash. Level 3 is next.

### Lines after a loss

Nell: "The tent is folding. We can try another Saturday."

If a mill was planted, Nell instead: "They planted a mill on the path. The fair packs up."

If strays hit 80, Nell instead: "Too many pals on the path. The fair can't hold them."

---

## Level 3 — The One-Day Outlet

### Where it picks up

A weekday evening after the fair. The flyer on the dash is the tycoon's comeback: a one-day outlet in a warehouse lot, where he hopes to restock a new mall. Nell radios that the green pad by the gate is a land option. Stamp it, and the corner lot can become the foundation. You came after work. The evening is the time you have.

### What the player sees at the start

A bright warehouse lot with striped awnings, not a dark warehouse. Three loading docks face the van: Stable Dock, Paw Dock, and Feather Dock. Carriers are stacked on each dock, with pets bouncing in the windows and stickers on the bars. The van starts at the west gate. The Breeder Tycoon stands on a crate at the back with his megaphone. He does not chase. He waves in trucks. One restock truck loops in from the east gate. A green pad by the west gate reads LOT OPTION. A corner clock reads "Evening left" and starts at 4:00 on medium.

### Goal

Empty all three docks, keep them empty together, and stamp the land option.

### How it is won

Open a carrier and the pets hop out as strays on the lot. Lead them into that dock's mint pen. A dock reads EMPTY when its carriers are open, its pets are in the pen, and none of its pets are loose. When all three docks read EMPTY at the same time, drive onto the LOT OPTION pad and stay there for 5 seconds. A stamp animation plays. A paper deed flutters onto the dash: "Option to buy: the corner lot." The tycoon drops his megaphone, it bonks his foot, and he hops offscreen.

### How it is lost

- The evening clock hits 0 before the stamp.
- A restock truck that reaches an EMPTY dock closes the carriers and puts that dock back in stock. The first time this happens, show the announcement "The tycoon restocked a dock!" and keep playing. The second completed restock ends the level. The sale is back on.
- Loose pets reach 60. Opened carriers that were never penned count toward that number.

Any loss shows the loss lines, then a retry of this level. The fair win and the PetMall win stay won.

### What is new compared with round 1

- Docks and carriers replace ingredient recipes and meal submits.
- Restock trucks replace the tycoon walking from mill to mill. He talks from his crate and calls trucks. He does not catch the van or delete ingredients.
- The win prize is the land deed, not a 5/5 mill clear.
- The map is the outlet lot. There is no shelter to build and no neighborhood adoption circle.
- One restock is a setback. A second restock ends the level. Round 1 lets rebuilds continue until the boss clock.

Helper vans may pen pets. They cannot sit the pad for the stamp. The deed is yours.

### Lines before the level

Tycoon: "Outlet prices! One day only! These pets are inventory!"

You: "They are not inventory."

Nell, over the van radio: "Empty the docks and stamp the pad. That lot can be your door."

### Lines after a win

You: "The corner lot. We could really build it."

Nell: "Then build it. I'll bring the ribbon."

Tycoon, smaller as he leaves: "This was a limited-time offer anyway!"

The deed is on the dash beside Pip's star. Level 4 is next.

### Lines after a loss

Tycoon: "Sale extended! Come back when your evening is longer."

Nell: "The pad didn't stamp. The lot is still a flyer."

---

## Level 4 — Ribbon Day

### Where it picks up

A later weekend. The deed is on the dash next to Pip's star. The corner lot is yours to open. This is the sticky note coming true. Nell has tables up and families waiting. The tycoon crashes the party with one "going out of business" float because he still has confetti and no mall. He is the last gag of the same story. When the ribbon is cut, the foundation is open, and the plot stays open with the door. There is no new villain and no next scheme.

### What the player sees at the start

A small sunny lot. Confetti is already in the air. The foundation shelter stands in the center with the doors closed and the sign dark. The blank line on the sign is the player's nickname. A ribbon stretches across the driveway. About eight cartoon families wait on the sidewalk, waving. A corner clock reads "Guests stay" and starts at 3:30 on medium. At the edge of the lot, one parade float holds the tycoon in a paper crown. The float has already popped 8 strays onto the grass. One folded booth rides on the back of the float, covered in price tags, not yet set up.

### Goal

Bring every parade stray inside the foundation, pack up the sneaky booth, and drive through the ribbon while the guests are still there.

### How it is won

The float drops 4 more strays every 30 seconds and stops after 20 strays have been dropped in all, including the 8 already on the grass. Lead strays through the foundation doors. Pull up to the folded booth and shut it down with the same camp-shutdown play as round 1. It packs into a suitcase and is gone. When outdoor strays are 0 and the booth is packed, drive the van through the ribbon. The doors open. The sign lights with the nickname and a small star. Families cross the ribbon. The paper crown falls off the tycoon. He waves a tiny flag that says COUPON EXPIRED and rolls the float away. Nothing new arrives after he leaves.

### How it is lost

- The guest clock hits 0 while any stray is still outside or the ribbon is still up. The families head home and the opening pauses.
- The booth is ignored for 40 seconds and finishes setting up on the lot. The permit pauses.
- Outdoor strays reach 40. The lot is too full to hold the party.

Any loss shows the loss lines, then a retry of this level. The deed stays on the dash. The run does not return to round 1 and does not take the lot away.

### What is new compared with round 1

- The shelter is the foundation, and it is already built. You do not buy it, and you do not clear a map to summon a mall.
- The win is a ribbon plus an empty yard. It is a ceremony.
- Guests leaving is a way to lose.
- There is one booth, not a wave of camps.
- The tycoon exits on a joke flag. The last card is the lit sign and the open door.
- Pip's star moves from the visor to the front door in that closing card.

Helper vans may carry strays to the doors. They cannot drive the ribbon. The sign lights for you.

### Lines before the level

Nell: "Tables are up. Families are here. The sign is waiting on you."

You: "Pip's star belongs on that door."

Tycoon, far off, megaphone, cheerful and ridiculous: "Parade special! Free strays with every confetti!"

### Lines after a win

This closing card is about 15 seconds. The sign is lit. Pets are in the yard. Families are crossing the ribbon. The van is parked, star gone from the visor, star on the door.

You: "We're open."

Nell: "Not someday. Today."

You: "The van can take a lunch hour again tomorrow. This door will be here when it gets back."

A button reads **Back to the neighborhood**. It returns to the solo menu. The story run is complete. Choosing solo again starts a new game at the opening scene and round 1, which is still the live neighborhood match.

### Lines after a loss

Nell: "Ribbon stays folded. The lot is still yours. We'll set the tables again."

If the booth set up, Nell instead: "That booth got its table out. The permit takes a breath. We reset the chairs."

If strays hit 40, Nell instead: "The yard is too full to cut a ribbon. We gather them and try the doors again."

---

## Order

1. Opening scene, with Skip, then round 1 unchanged.
2. Full PetMall clear, then the bridge, with Skip, then **Saturday on the Parkway**.
3. Fair win, then **The One-Day Outlet**.
4. Deed stamp, then **Ribbon Day**, which opens the foundation and ends the story.
