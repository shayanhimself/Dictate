# Custom words

Add names that Dictate gets wrong in **Settings > Words**. With an empty list nothing extra is downloaded or run.

<img src="screenshots/settings-words.png" width="420" alt="The Words tab in Settings, with a list of custom words">

- After Parakeet Ultra writes the text, a second model compares the audio with your words and corrects the text.
- **Sounds like** lists other spellings to look for. **Never replace** protects ordinary words that sound
  similar, such as "queen" for "Qwen".
- Words need at least 3 letters.
- The second model only knows English. In other languages, only the exact "sounds like" spellings are replaced.
- Import and Export let you back up or share the list.

## Edit the list as a file

The list is a JSON file, so you or an agent can edit it without opening Settings:

```
~/Library/Application Support/Dictate/words.json
```

```json
[
  { "word": "Vitest" },
  { "word": "Supabase", "aliases": ["Superbase"], "neverReplace": ["super base"] },
  { "word": "Qwen", "aliases": ["Quen"], "neverReplace": ["queen"] }
]
```

| Field | Needed | Meaning |
|---|---|---|
| `word` | Yes | The correct spelling, at least 3 letters |
| `aliases` | No | "Sounds like": other spellings to look for |
| `neverReplace` | No | Ordinary words that must never become this word |

- Create the file if it does not exist yet.
- Dictate uses changes as soon as the file is saved. No restart is needed.
- If the file has a mistake, Dictate keeps using the last good list and shows the problem in **Settings > Words**.
