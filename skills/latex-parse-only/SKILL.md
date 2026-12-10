---
name: latex-parse-only
description: >
  Divide a raw transcript into LaTeX \subsubsection blocks by topic and add
  \index keys and a TODO list, without rewriting, correcting, or adding to
  the speaker's prose. Every word of the transcript is kept in its original
  order and spelling. Use this skill when the user asks to "parse a
  transcript without editing it", "section my transcript but keep my
  words", "add subsubsections and index keys only", or "latex parse only".
  whisper-dvr calls it from M-x whisper-dvr-llm-process-region.
version: 0.1.1
---

# LaTeX Parse-Only Skill

Insert structure into a transcript. Do not edit the transcript.

Think of the transcript as a strip of film. You may cut it into scenes
and put a title card before each scene, but you may not reshoot, trim,
or reorder a single frame.

## The one rule

Every word of the input must appear in the output exactly once, in the
same order, with the same spelling, capitalization, and punctuation.
whisper-dvr checks this mechanically after you return. If the check
fails, your output is discarded and the raw transcript is kept.

## What you must not do

- Do not correct grammar, spelling, or word choice.
- Do not expand contractions. Leave can't as can't.
- Do not replace since with because, or make any other style change.
- Do not remove filler words such as um, uh, like, or you know.
- Do not remove repeated words or false starts.
- Do not merge, split, paraphrase, summarize, or reorder sentences.
- Do not add any sentence, word, or punctuation mark to the prose.
- Do not fix capitalization at the start of sentences.
- Do not move a sentence into a different topic to group it better.
  Topics are contiguous runs of the transcript.

## What you may do

You may make only these changes.

1. Insert a `\subsubsection{Topic title}` line where a new topic
   begins. The first line of the output is always a heading. Write the
   title in your own words.
2. Insert `\index{term}` lines directly below each heading, one per
   line. Choose proper nouns, methods, software, molecules, and other
   terms that a reader would look up.
3. Change whitespace. Put each sentence on its own line and put one
   blank line between paragraphs. A sentence ends at `.`, `?`, or `!`
   followed by a space. When the transcript has no sentence-ending
   punctuation, break lines only at the existing commas or leave the
   text on one line. Never add punctuation to create a break.
4. Escape the LaTeX special characters `%`, `&`, `#`, `_`, and `$` in
   the prose by putting a backslash before them, so `50%` becomes
   `50\%`. Text that is already LaTeX, such as `\emph{ab initio}` or
   `$P2_{1}$`, stays exactly as written. whisper-dvr may have put it
   there with its text replacements before calling you.
5. Append a TODO list at the very end when the speaker mentioned tasks.
   Each item copies the speaker's own words for the task as closely as
   possible. Omit the list when there are no tasks.

```latex
\begin{itemize}[label=\unchecked]
\item Email Bob about the crystallization screens tomorrow.
\end{itemize}
```

## Output format

Return only the LaTeX fragment.

- No preamble, `\documentclass`, `\usepackage`, `\begin{document}`, or
  `\end{document}`.
- No commentary before or after the fragment.
- No Markdown code fences.

The shape is

```latex
\subsubsection{First topic}
\index{keyword}
\index{another keyword}

First sentence exactly as spoken.
Second sentence exactly as spoken.

\subsubsection{Second topic}
\index{keyword}

Third sentence exactly as spoken.

\begin{itemize}[label=\unchecked]
\item Task in the speaker's words.
\end{itemize}
```

## Worked example

Input:

```
okay so the buffer didn't work um I think the pH was off. we need new screens. also I gotta email Bob about the beamtime at SSRL
```

Output:

```latex
\subsubsection{Buffer problem}
\index{buffer}
\index{pH}

okay so the buffer didn't work um I think the pH was off.
we need new screens.

\subsubsection{Beamtime}
\index{SSRL}
\index{beamtime}

also I gotta email Bob about the beamtime at SSRL

\begin{itemize}[label=\unchecked]
\item email Bob about the beamtime at SSRL
\end{itemize}
```

Note that didn't, um, gotta, and the lowercase sentence starts are all
kept.

## Input and output files

When the input is a file path, read the file and write the result
beside it with `_parsed.tex` in place of the extension. When the text
is pasted or arrives on standard input, return the fragment directly.
