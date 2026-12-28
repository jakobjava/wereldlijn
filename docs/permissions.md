# What the app may do on the phone, and why

It asks for nothing as it opens. Once *Record my line* is on, it says one at a time
what it can't do without.

| Permission | What for | Without it |
|---|---|---|
| Location, precise | the line itself | nothing is recorded |
| Location, all the time | to go on after the phone was started anew, and while nobody looks | recording ends when Android ends it |
| Physical activity | the step counter: it knows of a step long before the satellites know of a movement, and wakes the tracker as one comes up from the U-Bahn | the tracker wakes later |
| Notifications | the one that says it records, and can stop it | it records, but unseen |
| Battery, not restricted | Android else stops it halfway through a day, and wakes it late | gaps |
| All files | only to read lines an earlier installation left in `Documents/wereldlijn`; asked for only if you press that | those aren't shown on the phone; at the computer they are |

These Android grants without asking:

- **Internet, and the network's state:** the map; and which Wi-Fi the phone is on.
  Being on the one at home says it needn't look for satellites. The names of
  access points stay on the phone.
- **A service in the foreground, after starting up, and keeping awake** for a
  moment: so that recording goes on.
