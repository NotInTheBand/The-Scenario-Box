# Gods Eye View: what somebody at another window may ask for

**Not switched on.** Today only the host changes the battle, and nothing that a joined player sends leads to a change. This page says what the battle looks at once others may ask, too. The part that looks is `scenario_box/gods_eye/gate.gd`, and nothing uses it yet. It was tried outside the game only (December 2026).

The window that asks is somebody else's computer, and its copy of the mod can be a changed one. So the battle believes nothing it says. Who is asking comes from the connection, never from the message.

## In this order

1. **Time.** Everybody has a purse of the battle's time: 0.25 s in hand, 0.05 s back every second. What a request really took is taken off, also if it was refused. With an empty purse the answer is `busy`, and nothing was looked at. A number of requests would be no fair limit, because in a large mission a new trigger takes the battle about 50 ms and an order less than 10 (cloud computer with four cores).
2. **Clean.** Letters that can't be seen are taken out of texts. A number beyond 100,000, something nested too deep, or anything that isn't plain data is refused as `wrong`.
3. **Shape.** `actions.gd` knows what belongs into each action.
4. **What only the battle fills in.** Some fields say how something is taken back (`INNER` and `INNER_IN` in `gate.gd`), and new things get their names from the battle. A window that sends one hears `wrong`. Taking back is a request of its own, without data. Single men are named by their number in the match (`@412`).
5. **May they?** The rights are asked at the moment in which the request is done, not when it arrives. So taking them away counts for what is still on its way. Keeping the battle as a scenario and holding the clock are the leader's alone. Ending the battle is for the leader and for a role that belongs to no side, also when it happens through a trigger, or when a sleeping trigger that does it is turned on. The answer is `not_yours`.
6. **How much one person leaves.** At most 100 triggers, 100 places and 40 goals at a time. Then `no`, until one is taken out.
7. **The rest** the parts of the mode know, as they do for the host: is it still there, is there room, does the mission stay sound.

The leader, who decides in this battle, has no purse and no limit on what they leave. The other questions count for them, too.

## For whoever calls it

    gate.tick(seconds)                      # in every picture, before the first request
    while gate.has_room() and <something waits>:
        var from := Time.get_ticks_usec()
        var answer: Dictionary = gate.look(who, action, may)     # may: from rights.gd, now
        if answer.ok:
            answer = <do it>(answer.action)                      # never what was sent
        gate.took(who, (Time.get_ticks_usec() - from) / 1e6)     # also after a refusal

Take one request from each person in turn, so that nobody waits behind somebody else's heap. `begin()` belongs to every new battle.

Whoever gives an action a new field decides in `gate.gd` whether a window may send it. `dev/tests/gate.gd` fails until then.

## Somebody drops out

`gods_eye/absent.gd` says how long what they led waits for them: 15 seconds of battle. A pause costs nothing. Whoever leaves by themselves or is removed isn't waited for. Times away add up and are forgotten slowly, so a line that breaks again and again doesn't hold on to men that nobody leads.

    absent.lost.connect(func(who): desk.lost(who, "..."))
    absent.went(who, left)                  # the line is gone. left: for good
    absent.came(who)                        # here again. Their rights are asked anew
    absent.tick(seconds)                    # of battle, 0 in a pause
    absent.waits(who)                       # nothing of theirs goes back yet

While somebody is away, their units go on with the orders they have, and they themselves can change nothing. What they placed stays in any case. `begin()` belongs to every new battle. After a change run `dev/tests/absent.gd`.

## What it doesn't do

Whoever has the right to triggers can still decide a battle: they can bring about what one of the mission's own triggers waits for. No check could tell that from good play. So everybody is told before they agree, and the host can take the mode away at any moment.
