---
name: explain
description: Write an explanation as a markdown page and show it over this session in an agterm overlay, rendered with the terminal theme, instead of a long reply in the terminal. Use when the user types "/explain", or asks to explain, summarize or recap something "страницей", "в оверлее", "чтобы удобно читать", "покажи как документ". Fast and plain; for a styled HTML page use /agdoc instead.
---

# explain

The argument is the subject and, optionally, the audience ("для новичка", "кратко", "что изменилось").
No argument: explain what the conversation is about right now.

## Write

- Plain GFM markdown, no HTML. Speed matters more than looks: write the explanation once, no
  second copy, no summary of the summary.
- Shape for reading, not for the terminal:
  - `#` title, then a 2–4 sentence **Коротко** paragraph with the answer.
  - `##` sections in the order a reader needs them; context before details for a newcomer.
  - Bold lead words in lists, tables for comparisons and key/value facts, fenced code only where
    code or commands are the point, `>` for one important caveat.
  - Short paragraphs; no walls of text, no decorative emoji.
- Write in the language of the conversation.
- Facts only from the conversation, files read or commands run; anything else marked `[предположение]`.
- Save to the session scratchpad when the system prompt names one, else `/tmp/explain/`, as
  `<topic-slug>.md`. A follow-up asking for changes rewrites the same file.

## Show

```bash
~/.claude/skills/explain/show.sh <file.md>
```

It opens the page as a 95% panel over this session (the user closes it with ⌘W), reloads it when
the same file is already shown, and replaces another page.

Reply with one line: what the page covers and its path. Do not repeat the content in the reply.
