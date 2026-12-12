# Archelon Settings: the page format

Settings is data. `schema.js` lists the sections; `ArchelonSettingsView.qml` draws any of
them; `ArchelonSettings.qml` reads and writes the values. A setting is one line here.

## A section

```js
{ id: "sound", title: "Sound", icon: "volume_up",          // Material Symbols name
  blurb: "Speakers, microphones and the sounds Archelon makes",  // under the title, and in search
  rows: [ ...rows ],
  pages: { advanced: { title: "Advanced", rows: [ ...rows ] } } }  // sub-pages, reached by a `page` row
```

## Rows (exactly one of the kind keys)

| Row | Means |
|---|---|
| `{ group: "Output" }` | a heading; the rows under it form one card |
| `{ toggle: KEY, label, hint? }` | on/off |
| `{ slider: KEY, label, min, max, step?, unit?, hint? }` | a number; `unit` "%", "px", "ms", "s", "min" |
| `{ choice: KEY, label, options: [[value, "Label"], ...], hint? }` | one of a few (a segmented control for ≤4, a menu above) |
| `{ text: KEY, label, placeholder?, hint? }` | a line of text |
| `{ color: KEY, label, hint? }` | a colour |
| `{ action: "Label", hint?, run: [argv] \| call: "name", terminal?, confirm?, icon? }` | a button row. `run` starts a program (`terminal: true`: in the terminal (`archelon-terminal`, Ghostty), for anything that asks for a password); `call` is a named controller function (see below); `confirm`: press twice |
| `{ page: "id", label, hint?, icon? }` | opens one of this section's `pages` |
| `{ custom: "Name", ...props }` | a component: `Custom/Name.qml` (lists, editors, live device UI) |
| `{ info: "text" }` | a line of explanation |

Every row may also have:
- `when`: shown only if true. `"key"` (truthy), `"!key"`, `"key=value"`, `"key!=value"`; keys as below.
- `keywords: [...]`: more words search should find it by.
- `after: "name"`: a controller function to call after the value changes (`call` names).

## Keys

| Key | Stored in |
|---|---|
| `"name"` | `SettingsData.name`, written with `SettingsData.set("name", v)` |
| `"session:name"` | `SessionData.name`, written with `SessionData.set("name", v)` |
| `"bar:name"` | the bar being edited (`SettingsData.updateBarConfig(id, {name: v})`) |
| `"cmd:name"` | an Archelon command's state (controller: `cmdState.name`, set by `call`) |

Values are the stored values (numbers for enums, not labels).

## Rules for writing rows

- Labels are plain and short ("Show seconds", not "Enable Seconds Display Toggle").
  Sentence case. Hints say what changes, in a few words, only when the label can't.
- The section page holds what most people change. Everything else goes on the section's
  `advanced` page. Nothing appears twice.
- Prefer Archelon's own tools: colours via `archelon-theme` (there is one look),
  updates via `archelon-update`.
