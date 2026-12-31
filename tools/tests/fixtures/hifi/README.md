# Fixtures of the Hi-Fi page

Bytes the two devices of the maintainer actually answered on 30 December 2026,
used by `tools/tests/hififsapi.test.mjs`. They are not written to the shape the
public documentation describes: three behaviours of these firmwares differ from
it (the verb inside the path, a refusal arriving with HTTP 200, a paging key
starting at 4294967295), and an invented fixture would have followed the
documentation. The measurements and the commands that reproduce them are in
`docs/work/page-hifi/design-page-hifi.md` §1.

| File | Where it came from |
|---|---|
| `device-majority.xml`, `device-technisat.xml` | `GET http://<host>/device` |
| `get-power-on.xml` | `GET/netRemote.sys.power` on the Majority (awake) |
| `get-power-standby.xml` | same node on the TechniSat (asleep — the usual state of these radios) |
| `get-volume.xml`, `get-mute-off.xml`, `get-mode.xml` | `GET/netRemote.sys.audio.volume`, `…audio.mute`, `netRemote.sys.mode` on the Majority |
| `get-volumesteps-33.xml` | `GET/netRemote.sys.caps.volumeSteps` (33 on both models) |
| `get-radioid-majority.xml`, `get-radioid-technisat.xml` | `GET/netRemote.sys.info.radioId`, the identity of each unit |
| `get-version-majority.xml` | `GET/netRemote.sys.info.version` |
| `get-station-name.xml` | `GET/netRemote.play.info.name` (TechniSat) |
| `get-text-padded.xml` | `GET/netRemote.play.info.text` (Majority, DAB+ running) — the trailing spaces are the device's fixed-width padding, they are part of the fixture on purpose |
| `get-node-does-not-exist.xml` | `GET/netRemote.nav.action.loadPresetsList` (TechniSat): a node this firmware does not have |
| `list-validmodes-majority.xml` | `LIST_GET_NEXT/netRemote.sys.caps.validModes/4294967295?maxItems=16` — 11 sources, ends with `<listend/>` |
| `list-validmodes-technisat.xml` | same request on the TechniSat — 9 sources, and **the same keys mean other inputs** (key 4 is DAB+ on one, FM on the other) |
| `list-page-partial.xml` | same request with `maxItems=2`: a page that is not the end, so no `<listend/>` |
| `list-end.xml` | same request with the key of the last item: `FS_LIST_END` |
| `list-node-blocked.xml` | `LIST_GET_NEXT/netRemote.nav.presets/…`: the presets, blocked on both models by six different attempts (design §1.3) |
| `list-presets-arme.xml` | `LIST_GET_NEXT/netRemote.nav.presets` **armé** : la forme mesurée sur le Majority le 31 décembre (clés de base 0, champs `name`/`type`/`url`, aucun `<listend/>` quand la page s'arrête à `maxItems`). Les noms de stations sont **inventés** : la liste de l'utilisateur ne va pas dans un dépôt public |
| `set-ok.xml` | `SET/netRemote.sys.audio.mute`: a write accepted, FS_OK with no `<value>` |

Two shapes are **not** here, and the tests say so instead of inventing bytes:

* `FS_OUT_OF_RANGE` is named by the grammar of this API (design §1.1) but was
  never captured here, so no fixture carries it. The suite tests it as a literal
  string, as one more status that must never read as a success;
* a transport failure (an unplugged radio) answers with no body at all, so the
  test feeds an empty body rather than a file.

The device code (PIN) does not appear in any fixture: these bodies never carry
it, and no request line is stored here.
