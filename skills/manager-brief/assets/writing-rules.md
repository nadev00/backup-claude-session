# Writing and editing checklist

Run this as an editing pass AFTER the draft exists. Fix, don't defend.

## Words

- Prefer the short, familiar, concrete word: buy not purchase, help not
  assist, use not utilize, about not approximately, start not initiate.
- Cut buzzwords and padding nouns ending in -ion / -ment when a verb works:
  "we validated" not "we performed validation".
- Active voice, name the actor: "We reviewed the data", not "The data was
  reviewed".
- Kill filler openers: "there is", "there are", "it should be noted that",
  "in order to" (just "to").
- Sentences: average 15-20 words, split anything over 25. One idea per
  sentence. Paragraphs: one topic, 5 sentences max; 1-2 sentences is fine.
- Cut roughly half of what a formal doc would say. If a sentence doesn't
  help the reader decide or understand, delete it.
- No em dashes anywhere. Use a comma, colon, parentheses, or a new
  sentence instead.

## Tone

- Write like you'd talk to the reader one-to-one: warm, direct, confident.
  A knowledgeable friend, not a lawyer and not a mascot.
- Use positive contractions (it's, we're, you'll, let's). Avoid negative
  ones (can't, don't) when speed of reading matters; "cannot" scans fine.
- State facts plainly. No boasting, no "blazingly fast", no "simply".
  Objective wording is what keeps friendly writing credible.
- Read it aloud. If a sentence doesn't sound like speech, rewrite it.

## The bracket rule (jargon handling)

- Trigger: any technical term or advanced (C1/C2-level) word the reader
  might not use themselves. When in doubt, bracket it.
- Format: the word, then a plain explanation in square brackets, 10 words
  or fewer: "idempotent [safe to run twice, same result]",
  "webhook [an automatic call one system sends another]".
- First use only. After that the bare word is fine.
- Don't bracket words the reader certainly knows (API, deploy, database
  for an engineering manager). Over-explaining taxes attention too.
- If one sentence needs three brackets, the sentence is too technical:
  rewrite it in plain words instead of decorating it.

## Scanability

- Headings must work as an outline: reading only the headings should tell
  the story. Make them specific ("What changed", never "Overview").
- Sentence-case headings, front-load the key word, no trailing period,
  parallel structure at the same level.
- Never stack two headings with no text between them.
- Use bullets for parallel items (3-7 per list), tables for anything
  enumerable or comparable, bold for the few key numbers and phrases.
- Front-load everything: most important point first in the doc, in each
  section, in each sentence.
- Never let color or bold be the only signal. Pair warnings with a word
  ("Heads up:", "Risk:").

## Final QA pass

1. Headings-only read: story still clear?
2. TL;DR alone: what, why, status all answered?
3. Layer 1 (TL;DR + big picture) stands alone; Layer 2 covers every shipped component?
4. Every fancy word bracketed at first use, none over-bracketed?
5. Any sentence over 25 words left? Split it.
6. Read the risks section as the manager: does it feel honest?
7. Both files say the same thing; nothing exists in one but not the other.
