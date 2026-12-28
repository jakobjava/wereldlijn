# 4. The map from OpenFreeMap, drawn here

**Status:** accepted, 2026-12-28

**Context.** The map should look as the app wants it, with the line as the
brightest thing on it. Pictures of a map made by others can't.

**Decision.** Vector tiles from OpenFreeMap, which needs no key and no account, read and
drawn by the app itself. Tiles looked at are kept on the disk for half a year. Nothing
is fetched that isn't looked at. The app sends nothing about itself or its user.

How high the land is comes from [Mapterhorn](https://mapterhorn.com), on the same terms:
no key, no account, open data, in Germany measured to the metre. Without it the map is
flat, and else the same.

**Consequences.** Any place looked at once can be seen without a network. The service
could end; then another with the same scheme (OpenMapTiles) takes its place by changing
one address. It sees which squares are looked at, which the README says.
