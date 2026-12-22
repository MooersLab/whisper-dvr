![Version](https://img.shields.io/static/v1?label=whisper-dvr&message=0.13&color=brightcolor)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](https://www.gnu.org/licenses/gpl-3.0)
[![Emacs](https://img.shields.io/badge/Emacs-27.1+-purple.svg)](https://www.gnu.org/software/emacs/)

# whisper-dvr
Transcribe audio files from digital voice recorders (DVR) directly in Emacs using [whisper.el](https://github.com/natrys/whisper.el).
I use this Elisp package twice a day after each commute.
I use this package with a Sony IC Recorder (https://rd1.sony.net/help/icd/u57/h_uc/), which I purchased for $80 in January 2024.
This electronic device has had a high return on investment.
I have used it for about 1000 hours.

As of version 0.6, you can process that transcript by sending it to an LLM, applying a transcript-parser skill, and returning the parsed transcript with a TODO list at the bottom.
You can do live transcription with the whisperer package.EL by running the whisper–run command.
You can select the directly dictated transcript, make a region from it, and then run the library command M-x whisper-dvr-llm-process-region.
As of version 0.9, that command applies the latex-parse-only skill, which divides the text into `\subsubsection` blocks by topic, adds `\index` keys and a TODO list, and leaves every word you said unchanged.

As of version 0.8, the transcript first passes through your Voice-In Plus text replacements, which expand contractions and fix words that Whisper mishears.
You can apply the same replacements to any region, buffer, or file, and a companion Claude skill applies them outside Emacs.

I have everything set up to work with LaTeX, which is more capable than Markdown.
Nonetheless, you can translate the LaTeX into Markdown using Pandoc or an LLM.

## Problem addressed: select an MP3 file to be transcribed from a menu generated from a folder on the DVR.
This package eliminates the need to change the file path from the current file path to the audio file's path when running whisper-file.
It reduces friction when transcribing multiple audio files daily, such as those from the morning and evening commutes.


<p align="center"><img src="./images/audioFileListing.png" alt="HTML5 Icon" style="width:514px;height:145px;"></p>


## Table of Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
  - [From MELPA](#from-melpa)
  - [Manual Installation](#manual-installation)
  - [Installing the Info Manual](#installing-the-info-manual)
- [Configuration](#configuration)
- [Usage](#usage)
  - [Tutorial: Basic Transcription Workflow](#tutorial-basic-transcription-workflow)
  - [Tutorial: Batch Processing Multiple Recordings](#tutorial-batch-processing-multiple-recordings)
- [Keeping the Raw Whisper Transcript](#keeping-the-raw-whisper-transcript)
- [LLM Post-Processing](#llm-post-processing)
  - [Tutorial: Turning on post-processing with Claude Code](#tutorial-turning-on-post-processing-with-claude-code)
  - [Watching the progress of the LLM](#watching-the-progress-of-the-llm)
  - [Keeping earlier transcripts out of the result](#keeping-earlier-transcripts-out-of-the-result)
  - [Choosing the model or harness](#choosing-the-model-or-harness)
- [Automatic Deletion of Processed Recordings](#automatic-deletion-of-processed-recordings)
- [Text Replacements](#text-replacements)
  - [Tutorial: turning on text replacements](#tutorial-turning-on-text-replacements)
  - [Text that did not come from the DVR](#text-that-did-not-come-from-the-dvr)
- [Commands](#commands)
- [Testing](#testing)
  - [Tutorial: Running the Test Suite](#tutorial-running-the-test-suite)
- [Contributing](#contributing)
- [License](#license)

## Features

- **Interactive file selection** with completion showing filename, size, and modification time
- **Multi-format support** for MP3, WAV, and M4A audio files
- **Seamless integration** with whisper.el for high-quality transcription
- **Configurable DVR path** supporting different recorder setups and operating systems
- **Safety checks** preventing accidental overwrites in read-only buffers
- **Optional LLM post-processing** that turns the raw transcript into structured LaTeX with the transcript-parser skill, using Claude Code, the Anthropic API, a local model, any command line harness, or an Emacs Lisp function
- **Bulk clearing** of every audio file on the DVR in one operation, with trash support
- **Optional automatic deletion** of each recording from the DVR once it has been transcribed and, when the LLM runs, parsed, so the recorder is empty and ready to eject
- **Text replacements** from a Voice-In Plus export that expand contractions and fix misheard words before the LLM runs, also available for any region, buffer, or file, and as a Claude skill
- **Comprehensive test suite** with unit and integration tests

## Requirements

- Emacs 27.1 or later
- [whisper.el](https://github.com/natrys/whisper.el) package
- A working Whisper installation ([whisper.cpp](https://github.com/ggerganov/whisper.cpp) or [OpenAI Whisper](https://github.com/openai/whisper))
- Optional, for LLM post-processing: [Claude Code](https://claude.com/claude-code), `curl` with an Anthropic API key, or a local model server such as [Ollama](https://ollama.com)

## Installation

### From MELPA

Once available on MELPA, install using your preferred method:

**Using `package.el`:**

```
M-x package-refresh-contents RET
M-x package-install RET whisper-dvr RET
```

**Using `use-package`:**

Obviously, we need to customize whisper-dvr-directory for your device.

```elisp
(use-package whisper-dvr
  :ensure t
  :after whisper
  :custom
  (whisper-dvr-directory "/Volumes/IC RECORDER/REC_FILE/FOLDER01"))
```

**Using `straight.el`:**

```elisp
(straight-use-package
 '(whisper-dvr :type git :host github :repo "MooersLab/whisper-dvr"))
```

### Manual Installation

1. Clone the repository:

```bash
git clone https://github.com/MooersLab/whisper-dvr.git ~/.emacs.d/site-lisp/whisper-dvr
```

2. Add to your init file:

```elisp
(add-to-list 'load-path "~/.emacs.d/site-lisp/whisper-dvr")
(require 'whisper-dvr)
```

### Installing the Info Manual

The package includes a comprehensive Info manual accessible from within Emacs.

#### Building from Source

1. Navigate to the package directory:

```bash
cd ~/.emacs.d/site-lisp/whisper-dvr
```

2. Build the Info file:

```bash
make info
```

3. Install system-wide (requires root):

```bash
sudo make install-info
```

Or install to a user directory:

```bash
make install-info PREFIX=~/.local
```

4. Add the directory to your Info path (if using a user directory):

```elisp
(add-to-list 'Info-additional-directory-list "~/.local/share/info")
```

#### Accessing the Manual

Once installed, access the manual within Emacs:

```
C-h i m whisper-dvr RET
```

Or use:

```
M-x info-display-manual RET whisper-dvr RET
```

## Configuration

### Basic Configuration

Set the path to your DVR's recording directory:

```elisp
(setq whisper-dvr-directory "/Volumes/IC RECORDER/REC_FILE/FOLDER01")
```

### Platform-Specific Paths

**macOS (Sony IC Recorder):**

```elisp
(setq whisper-dvr-directory "/Volumes/IC RECORDER/REC_FILE/FOLDER01")
```

**Linux:**

```elisp
(setq whisper-dvr-directory "/media/username/IC_RECORDER/VOICE")
```

**Windows:**

```elisp
(setq whisper-dvr-directory "E:/REC_FILE/FOLDER01")
```

### Recording Location Shortcuts

Sony recorders store recordings in two places: the built-in memory and a removable SD card.
The two locations use different folder layouts. 
Two variables hold those paths so that switching between them takes one command instead of a fresh directory prompt:

```elisp
(setq whisper-dvr-sd-card-directory
      "/Volumes/MEMORY CARD/private/SONY/REC_FILE/FOLDER01")
(setq whisper-dvr-internal-memory-directory
      "/Volumes/IC RECORDER/REC_FILE/FOLDER01")
```

Adjust the leading component on Linux (`/media/<user>/...`) or on Windows (`E:/...`). 
The SD card volume is also included in `whisper-dvr-volume-mount-points`, so `whisper-dvr-eject` unmounts it along with the recorder.

### Automatic Transcription Paths

Two further variables serve the automatic and remote paths:

```elisp
;; Regexp used when automatic transcription collects recordings.
(setq whisper-dvr-recording-regexp "\\.\\(?:mp3\\|wav\\|m4a\\|flac\\|ogg\\)\\'")

;; Local landing folder for files pulled from a phone or a cloud provider.
(setq whisper-dvr-base-directory "~/.emacs.d/whisper-dvr")
```

### Supported File Extensions

By default, whisper-dvr supports MP3, WAV, and M4A files. Add additional formats:

```elisp
(setq whisper-dvr-file-extensions '("mp3" "wav" "m4a" "ogg" "flac"))
```

### Complete Configuration Example

```elisp
(use-package whisper-dvr
  :ensure t
  :after whisper
  :bind (("C-c w d" . whisper-dvr)
         ("C-c w D" . whisper-dvr-set-directory)
         ("C-c w s" . whisper-dvr-set-directory-to-sd-card)
         ("C-c w i" . whisper-dvr-set-directory-to-internal-memory))
  :custom
  (whisper-dvr-directory "/Volumes/IC RECORDER/REC_FILE/FOLDER01")
  (whisper-dvr-sd-card-directory
   "/Volumes/MEMORY CARD/private/SONY/REC_FILE/FOLDER01")
  (whisper-dvr-internal-memory-directory
   "/Volumes/IC RECORDER/REC_FILE/FOLDER01")
  (whisper-dvr-file-extensions '("mp3" "wav" "m4a")))
```

## Usage

### Tutorial: Basic Transcription Workflow

This tutorial walks you through transcribing a recording from your digital voice recorder.

#### Step 1: Connect Your DVR

Connect your digital voice recorder to your computer via USB. Verify it is mounted:

**macOS:**
```bash
ls /Volumes/
# Should show "IC RECORDER" or your device name
```

**Linux:**
```bash
ls /media/$USER/
# Should show your device name
```

#### Step 2: Prepare Your Buffer

Open or create a file where you want the transcription to appear:

```
C-x C-f ~/notes/meeting-notes.org RET
```

Position your cursor where you want the transcription inserted.

#### Step 3: Run whisper-dvr

Invoke the transcription command:

```
M-x whisper-dvr RET
```

You will see a completion list showing your recordings:

```
Select audio file (5 available):
recording001.mp3                          2.1M  2024-01-15 10:30
recording002.mp3                          1.8M  2024-01-15 14:45
recording003.mp3                          3.2M  2024-01-16 09:00
...
```

#### Step 4: Select and Transcribe

Use completion (TAB, arrow keys, or type to filter) to select your recording, then press RET.

The transcription will be inserted at the point (Emacs cursor position) after processing completes.

#### Step 5: Review and Edit

Review the transcription and make any necessary corrections. Save your file:

```
C-x C-s
```

#### Step 6: Eject the DVR

This Bash function makes it easier. 
Uncomment the SDK line if you supplemented your DVR's memory with an SDK.
Edit "IC RECORDER" to match your DVR's name.

```bash
edvr() {
  # Move out of /Volumes to avoid "resource busy" errors
  cd ~
  
  # Use diskutil to safely unmount the specific volumes
  # diskutil unmount "/Volumes/SDK"
  diskutil unmount "/Volumes/IC RECORDER"
  
  echo "Unmounted DVR. Now safe to remove."
}
```



### Tutorial: Batch Processing Multiple Recordings

For processing multiple recordings efficiently:

#### Method 1: Sequential Processing

1. Create a new org file for all transcriptions:

```
C-x C-f ~/transcriptions/batch-2024-01.org RET
```

2. Add a heading for each recording:

```org
* Recording 001 - Morning Meeting
<cursor here>

* Recording 002 - Afternoon Session
<cursor here>
```

3. Position the cursor under each heading and run `M-x whisper-dvr` for each.

#### Method 2: Using Keyboard Macros

1. Start recording a macro:

```
C-x (
```

2. Perform one transcription:

```
M-x whisper-dvr RET <select file> RET
C-n C-n  ;; Move down past transcription
```

3. End macro recording:

```
C-x )
```

4. Repeat for remaining files:

```
C-x e e e  ;; Run macro multiple times
```

## Keeping the Raw Whisper Transcript

The text that reaches your buffer has usually passed through two editors.
The text replacements change words by rule, and the LLM then adds structure or rewrites the prose.
When the result looks wrong, you need the text exactly as Whisper returned it to tell which stage is at fault.
Version 0.11.0 keeps that copy for you.

The copy works like the carbon under a typed page.
It is made at the moment the words arrive, before any editor touches them.

By default, the copy goes to the buffer `*whisper-dvr-raw*`.
Each run adds an entry that begins with a header line, which gives the recording name, the time, and the word count.

```
==== 251217_0012.mp3  2026-12-17 03:45:00  (1842 words) ====
```

Run `M-x whisper-dvr-show-raw-transcript` to see the buffer.
To compare the raw text with the processed text, select the entry and the processed text in turn and run `M-x ediff-regions-wordwise`.

The buffer lasts only as long as the Emacs session.
To keep the copies on disk as well, use the file mode.

```elisp
(setq whisper-dvr-raw-transcript 'both)
(setq whisper-dvr-raw-transcript-directory "~/whisper-dvr-raw/")
```

A repeated phrase at the start of the raw copy, or a word count far below what you expect, points to Whisper and not to the LLM.

| Variable | Default | Purpose |
|----------|---------|---------|
| `whisper-dvr-raw-transcript` | `buffer` | `nil`, `buffer`, `file`, or `both` |
| `whisper-dvr-raw-transcript-buffer-name` | `"*whisper-dvr-raw*"` | Buffer that collects the raw transcripts |
| `whisper-dvr-raw-transcript-directory` | `whisper-dvr-raw/` in your Emacs directory | Directory for the `.raw.txt` files |

The option covers `whisper-dvr` and an interactive call of `whisper-dvr-transcribe-file`.

## LLM Post-Processing

whisper.el returns a raw transcript.
It has no headings, it keeps every filler word, and it buries action items in the middle of sentences.
Version 0.6.0 adds an optional second stage that sends the raw transcript to a large language model.
The model applies the `transcript-parser` skill and returns a structured LaTeX fragment with `\subsubsection` headings, `\index` keys below each heading, one sentence per line, expanded contractions, corrected grammar, and a closing checklist of TODO items.

Think of the two stages as a court reporter and an editor.
whisper.el is the reporter that records every word.
The LLM is the editor who turns the stenographic record into a clean document.
The editor works in the background, so Emacs stays responsive while the model thinks.

Since version 0.10.0, the editor may no longer touch your words by default.
The text replacements expand the contractions and correct the misheard words, and the LLM adds only the headings, the index keys, and the TODO list.
See [Keeping your prose in the DVR workflow](#keeping-your-prose-in-the-dvr-workflow).
Set `whisper-dvr-llm-keep-prose` to nil to get the rewriting editor described above.

### How it works

1. `whisper-dvr` transcribes the selected recording, and whisper.el inserts the raw text at point as before.
2. whisper-dvr captures that text through `whisper-after-transcription-hook` and `whisper-after-insert-hook`.
3. The raw text goes to the backend named `whisper-dvr-llm-backend` in an asynchronous process.
4. When the answer arrives, it replaces the raw text in the same buffer (or follows it, or opens in its own buffer, depending on `whisper-dvr-llm-insert-method`).

The raw transcript is never lost.
If the request fails or times out, the raw text stays in place, and a message explains why.
If you edit the raw text while the model is working, it inserts the result after your edited text instead of replacing it.

### Tutorial: Turning on post-processing with Claude Code

Claude Code is a harness, so it loads the `transcript-parser` skill from `~/.claude/skills/` by itself.

1. Confirm that `claude` runs from a terminal and that `~/.claude/skills/transcript-parser/SKILL.md` exists.
2. Add the following to your init file.

   ```elisp
   (setq whisper-dvr-llm-postprocess t
         whisper-dvr-llm-backend 'claude-code)
   ;; Emacs launched from the macOS Dock may not see your shell PATH.
   (setq whisper-dvr-llm-claude-program (expand-file-name "~/.local/bin/claude"))
   ```

3. Open the `.tex` or `.org` file that should receive the notes and run `M-x whisper-dvr`.
4. The raw transcript appears first, and the echo area reads "Please wait, the LLM is parsing the transcript. This step can take several minutes." The mode line shows a progress bar with the estimated time that is left. A minute or two later, the raw text is replaced by the parsed LaTeX.

A prefix argument inverts the setting for one run.
`C-u M-x whisper-dvr` skips the LLM when post-processing is on, and uses it when post-processing is off.

### Watching the progress of the LLM

The LLM step is the long part of a run.
Until version 0.12.0, the only sign of life was one line in the echo area.
The mode line now shows a progress bar while the LLM works.

<p align="center"><img src="./images/llm-progress-bar.gif" alt="Animation of the whisper-dvr progress bar at the left end of the Emacs mode line. The bar fills while the LLM parses a transcript, changes to a moving block when the run passes the estimate, and disappears when the parsed LaTeX replaces the raw text." width="884"></p>

The animation shows `M-x whisper-dvr-llm-process-region` on a short transcript in a terminal Emacs.
The bar is at the left end of the mode line because `whisper-dvr-llm-progress-position` is `left`.
A shell script that waits 11 seconds stands in for the LLM, and the estimate was set to 8 seconds so that both states of the bar appear.
Real runs take longer.

```
LLM / [#####.......] 42% about 1:10 left
```

- The bar fills from the left as time passes.
- The spinner after `LLM` turns once per second, so you can see that the request is alive.
- The percent and the time left come from an estimate.

The LLM returns its answer all at once and does not report how far along it is.
The bar therefore works like the arrival time on a car navigation system.
The length of the trip is known, the usual speed comes from earlier trips, and the two give the time that is left.

whisper-dvr times every run that succeeds.
It stores the length of the transcript and the time in `whisper-dvr-llm-timings.eld` in your Emacs directory.
The runs are kept apart by backend, model, and skill.

| Timed runs | How the estimate is made |
|------------|--------------------------|
| None | 20 seconds plus 8 seconds per 1000 characters |
| One or two | The average time per character of those runs |
| Three or more | A straight line through the runs, which separates the fixed start-up time from the time per character |

Expect the first bar to be rough, because it rests on the two starting values alone.
The estimate improves with each run.

When a run takes longer than the estimate, the bar stops claiming to know the time that is left.
A block moves back and forth, and the text shows the time that has passed.

```
LLM - [....###.....] 3:40 so far, longer than the estimate of 2:55
```

A second request that runs at the same time is counted after the bar as `+1`.
The bar leaves the mode line when the result arrives, when the request fails or times out, and when you run `M-x whisper-dvr-llm-cancel`.

The bar is an element of `global-mode-string`, which the standard mode line displays through `mode-line-misc-info`.
A custom mode line that omits `mode-line-misc-info` will not show the bar.
Set `whisper-dvr-llm-progress` to nil to turn the bar off.

The entries of `global-mode-string` sit near the right end of the mode line, where a long mode line is cut off.
Since version 0.12.1, the bar can lead the mode line instead.

```elisp
(setq whisper-dvr-llm-progress-position 'left)
```

The bar is then placed at the left end of the default `mode-line-format` while the LLM works and removed when the request ends.
A buffer that has its own `mode-line-format` does not show the bar in this position.

#### The progress bar in its own window

Since version 0.13.0, the bar can also appear in a small window at the bottom of the frame, and the mode line is left alone.
Think of the status strip at the bottom of a television picture.
It appears while there is something to report and leaves when the report is over.

<p align="center"><img src="./images/llm-progress-window.gif" alt="Animation of the whisper-dvr progress bar in a one-line window at the bottom of the Emacs frame, between the mode line and the echo area. The bar fills while the LLM parses a transcript, changes to a moving block when the run passes the estimate, and the window disappears when the parsed LaTeX replaces the raw text." width="884"></p>

One line in your init file turns it on.

```elisp
(setq whisper-dvr-llm-progress-position 'window)
```

A complete configuration with Claude Code looks like this.

```elisp
(use-package whisper-dvr
  :straight (whisper-dvr :type git :host github
                         :repo "MooersLab/whisper-dvr")
  :after whisper
  :bind ("C-c w d" . whisper-dvr)
  :config
  (setq whisper-dvr-llm-postprocess t
        whisper-dvr-llm-backend 'claude-code
        whisper-dvr-llm-progress t
        whisper-dvr-llm-progress-position 'window))
```

- The window is one line tall, spans the frame, and sits between the mode line and the echo area.
- It opens in the frame that is selected when the request starts.
- It is a side window, so `C-x o` skips it and `C-x 1` does not remove it.
- It is deleted when the last request ends, fails, times out, or is cancelled.
- If you delete the window yourself, it stays away for the rest of that request.
- If the window cannot be made, the bar goes to `global-mode-string` instead.

The animation was recorded in the same way as the first one, with a shell script that stands in for the LLM.

Table: where the bar appears for each value of `whisper-dvr-llm-progress-position`.

| Value | Where the bar appears | Best for |
|-------|-----------------------|----------|
| `right` (default) | In the mode line with the other entries of `global-mode-string` | A standard, short mode line |
| `left` | At the left end of the mode line | A long mode line whose right end is cut off |
| `window` | In a one-line window at the bottom of the frame | A crowded or custom mode line |

### Keeping earlier transcripts out of the result

Each recording should be parsed by itself.
Three features of Claude Code can break that rule, and the symptom is a parsed transcript that also holds text from several earlier recordings.
The settings in this section close those three routes.
They do not help when the raw transcript already holds the earlier text before the LLM runs.
That case has a different cause inside Emacs, and [Transcript contains earlier recordings](#transcript-contains-earlier-recordings) describes it.

1. **Auto memory.** Claude Code writes notes to `~/.claude/projects/<project>/memory/` and loads the start of `MEMORY.md` into every new session, including the print-mode sessions that whisper-dvr starts. Notes saved during earlier transcript runs can return with each new transcript.
2. **File tools.** The argument `--allowedTools Skill` approves the Skill tool in advance, but it does not remove the other tools. The job runs in the directory of the buffer that receives the text, so Claude Code could read older transcripts and `_parsed.tex` files stored there.
3. **MCP servers.** Claude Code loads every MCP server and connector that is configured for your account and for the working directory. A file system server can read older transcripts even when the built-in file tools are removed. A server with a tool schema that the API rejects makes the whole job fail with an HTTP 400 error.

Think of a lab notebook left open on the bench.
Each new student copies the earlier entries into a fresh report.
The settings below close the notebook and leave only the page that was handed in.

Since version 0.8.2, these settings are the package defaults, so a new installation needs no configuration.
The defaults are equivalent to the following.

```elisp
;; Turn off Claude Code auto memory for the jobs that whisper-dvr starts.
(setq whisper-dvr-llm-claude-set-env
      '("CLAUDE_CODE_DISABLE_AUTO_MEMORY=1"))

;; Offer only the Skill tool, and do not save the session to disk.
(setq whisper-dvr-llm-claude-args
      '("--output-format" "text"
        "--tools" "Skill"
        "--allowedTools" "Skill"
        "--no-session-persistence"
        "--strict-mcp-config"))
```

| Setting | What it does |
|---------|--------------|
| `CLAUDE_CODE_DISABLE_AUTO_MEMORY=1` | Turns off auto memory, so no notes are loaded or written |
| `--tools Skill` | Makes Skill the only available tool, so no files in the working directory can be read |
| `--allowedTools Skill` | Lets the skill run without a permission prompt |
| `--no-session-persistence` | Keeps the print-mode session from being saved to disk |
| `--strict-mcp-config` | Loads only the MCP servers named on the command line. None are named, so no MCP server is loaded |

The variable in `whisper-dvr-llm-claude-set-env` reaches only the Claude Code process that whisper-dvr starts.
The environment of Emacs and of other packages is left alone.

Two cases still need a change in your init file.

- If your init file sets `whisper-dvr-llm-claude-args`, your value replaces the default. Add the `--tools` pair, `--no-session-persistence`, and `--strict-mcp-config` to it, or remove your setting.
- If you run a version older than 0.8.2, add the `setq` of `whisper-dvr-llm-claude-args` shown above together with `(setenv "CLAUDE_CODE_DISABLE_AUTO_MEMORY" "1")`. That `setenv` call applies to every `claude` process started from Emacs.

Type the quotation marks as straight ASCII quotes.
Curly quotes pasted from a web page or a chat window cause a `void-variable` error when Emacs starts.

If you install whisper-dvr with straight.el or another package manager, Emacs loads the copy of the package that the manager keeps, not your working copy of the repository.
Update that copy, for example with `M-x straight-pull-package` and `M-x straight-rebuild-package`, and restart Emacs before you remove settings from your init file.

Run `M-x whisper-dvr-llm-test-backend` to confirm that the skill still loads.
If the test fails on your version of Claude Code, remove the `"--tools" "Skill"` pair and keep the other arguments.
Set `whisper-dvr-llm-claude-set-env` to nil if you want Claude Code to use its auto memory.
Notes that were saved before the change stay on disk but are no longer loaded.
Delete them from the `memory` folder of the matching project if you want them gone.

### Choosing the model or harness

| Backend | `whisper-dvr-llm-backend` | What runs the skill | Model setting |
|---------|---------------------------|---------------------|---------------|
| Claude Code | `claude-code` | `claude -p`, which loads the skill by name | `whisper-dvr-llm-model` passed as `--model` (nil uses the CLI default) |
| Anthropic API | `anthropic` | Messages API through curl, with SKILL.md as the system prompt | Defaults to `claude-sonnet-5-5` |
| Local model | `openai-compatible` | Ollama, llama.cpp server, LM Studio, vLLM, or OpenAI | Defaults to `llama3.1` |
| Any harness | `command` | A shell command that reads stdin and writes stdout | Replaces `%m` in `whisper-dvr-llm-command` |
| Emacs Lisp | `function` | A function such as a gptel or ellama wrapper | Up to the function |

Every backend except `claude-code` reads the skill text from `whisper-dvr-llm-skill-file` and strips its YAML front matter.
If that file is missing, it uses a condensed copy of the skill in `whisper-dvr-llm-default-instructions` instead.

**Local model with Ollama**

```elisp
(setq whisper-dvr-llm-postprocess t
      whisper-dvr-llm-backend 'openai-compatible
      whisper-dvr-llm-model "qwen2.5:14b")
;; llama.cpp server or LM Studio use a different port.
;; (setq whisper-dvr-llm-api-url "http://localhost:8080/v1/chat/completions")
```

**Anthropic API**

```elisp
(setq whisper-dvr-llm-backend 'anthropic
      whisper-dvr-llm-model "claude-sonnet-5-5")
;; The key comes from ANTHROPIC_API_KEY or from ~/.authinfo.gpg:
;; machine api.anthropic.com password sk-ant-...
```

The key is written to a private temporary file that curl reads, so it never appears in the process list.

**Another harness through the command backend**

```elisp
(setq whisper-dvr-llm-backend 'command
      whisper-dvr-llm-model "qwen2.5:14b"
      whisper-dvr-llm-command '("ollama" "run" "%m"))
;; Simon Willison's llm tool works the same way.
;; (setq whisper-dvr-llm-command '("llm" "-m" "%m"))
```

**gptel through the function backend**

```elisp
(setq whisper-dvr-llm-backend 'function
      whisper-dvr-llm-function
      (lambda (instructions transcript callback errback)
        (gptel-request transcript
          :system instructions
          :callback (lambda (response info)
                      (if (stringp response)
                          (funcall callback response)
                        (funcall errback (plist-get info :status)))))))
```

`M-x whisper-dvr-llm-select-backend` switches the backend and the model for the current session without editing your init file.

### Post-processing text that is already in a buffer or a file

- `M-x whisper-dvr-llm-process-region` sends the active region, or the whole buffer when no region is active, to the LLM with the latex-parse-only skill. See the next section.
- `M-x whisper-dvr-llm-replace-and-parse-region` applies the text replacements to the same text first and then calls the LLM with the latex-parse-only skill.
- `M-x whisper-dvr-llm-process-file` reads a transcript file such as `notes.txt` and writes `notes_parsed.tex` beside it, which matches the convention of the skill. With a prefix argument, it opens the new file.
- `M-x whisper-dvr-llm-cancel` stops every running request and leaves the raw text in place.

### Parsing a region without rewriting it

The transcript-parser skill corrects grammar, expands contractions, and repairs run-on sentences.
That freedom also lets the model rewrite passages and, at times, invent sentences you never said.
Version 0.9.0 gives `whisper-dvr-llm-process-region` its own skill, latex-parse-only, which may only add structure.

Think of the transcript as a strip of film.
The skill may cut it into scenes and put a title card before each scene, but it may not reshoot, trim, or reorder a frame.
It may insert `\subsubsection` and `\index` lines, change line breaks, put a backslash before `%`, `&`, `#`, `_`, and `$`, and append a TODO list.
Every other character of the prose stays as spoken, including contractions, filler words, and lowercase sentence starts.

The region command makes three changes compared with version 0.8.

1. It asks for the skill named by `whisper-dvr-llm-region-skill-name`, which is `latex-parse-only` by default.
   The DVR workflow and `whisper-dvr-llm-process-file` still use `whisper-dvr-llm-skill-name`.
2. It no longer applies the Voice-In text replacements or the contractions table first, and it leaves the note about replacements out of the prompt.
3. It checks the result word for word.
   The headings, index lines, TODO list, whitespace, and escaping backslashes are set aside, and the words that remain must match the raw text one for one.
   A result that fails goes to `*whisper-dvr-llm*`, the raw text stays in your buffer, and the echo area names the first word that changed.

#### Tutorial: installing the skill

1. Copy the skill into your Claude Code skills folder.

   ```bash
   cd ~/6112MooersLabGitHubLabRepos/whisper-dvr
   make install-skills
   ```

   The target copies `skills/latex-parse-only` to `~/.claude/skills/latex-parse-only`.
2. Restart Emacs, or run `M-x load-library RET whisper-dvr RET` after `make compile`.
3. Select a dictated passage and run `M-x whisper-dvr-llm-process-region`.
4. When the echo area reports "raw text kept because the prose changed at word ...", open `*whisper-dvr-llm*` to see what the model changed, and run the command again.

Backends other than `claude-code` read `whisper-dvr-llm-region-skill-file`.
When that file is missing, they receive the condensed copy in `whisper-dvr-llm-parse-only-default-instructions`.

To return the region command to the old behavior, set the skill back and turn the check off, because a rewrite always fails the check.

```elisp
(setq whisper-dvr-llm-region-skill-name "transcript-parser"
      whisper-dvr-llm-region-skill-file "~/.claude/skills/transcript-parser/SKILL.md"
      whisper-dvr-llm-region-verify nil)
```

### Keeping your prose in the DVR workflow

The transcript-parser skill edits heavily.
Version 0.10.0 lets the DVR workflow fix the words by rule and leave the rest of the prose alone.
The option `whisper-dvr-llm-keep-prose` is `t` by default, and it changes the workflow into three stages.

1. The text replacements run on the raw transcript.
   They expand contractions and correct misheard words from your table, and they never invent anything, because they are a lookup and not a model.
   Ambiguous contractions such as I'd are expanded from the next word, because the LLM is no longer allowed to resolve them.
2. The LLM runs the latex-parse-only skill on the replaced text.
   It adds `\subsubsection` headings, `\index` keys, and the TODO list.
3. The word-for-word check compares the result with the replaced text.
   A result that fails stays out of your buffer, the replaced transcript is kept, and the recording stays on the DVR even when automatic deletion is on.

Think of a typesetter who receives corrected copy from the proofreader.
The typesetter adds chapter titles and an index but is not allowed to change a word of the copy.

The same three stages are available for text that is already in a buffer.
Select the text and run `M-x whisper-dvr-llm-replace-and-parse-region`.
The replacements are made in the buffer first as one undo step, so a rejected LLM result still leaves you with the corrected text.
The command needs `whisper-dvr-replacements-file`, and it stops with an error when no rule file is set.

#### Tutorial: one-step transcripts that keep your words

1. Set up the text replacements as described in [Text Replacements](#text-replacements).
2. Install the skill with `make install-skills`.
3. Add these lines to your init file.

   ```elisp
   (setq whisper-dvr-llm-postprocess t
         whisper-dvr-llm-keep-prose t)
   ```
4. Run `M-x whisper-dvr` and pick a recording.
5. When the echo area reports "raw text kept because the prose changed at word ...", open `*whisper-dvr-llm*` to see what the model changed.
   Then select the transcript and run `M-x whisper-dvr-llm-process-region` to try the LLM step again.

To return the DVR workflow to the transcript-parser skill, which corrects grammar and rewrites, set the option to nil.

```elisp
(setq whisper-dvr-llm-keep-prose nil)
```

`whisper-dvr-llm-process-file` is not affected by the option and still uses `whisper-dvr-llm-skill-name`.

### LLM settings

| Variable | Default | Purpose |
|----------|---------|---------|
| `whisper-dvr-llm-postprocess` | `nil` | Send new transcripts to the LLM |
| `whisper-dvr-llm-keep-prose` | `t` | In the DVR workflow, run the replacements, then the parse-only skill, then the word check |
| `whisper-dvr-llm-keep-prose-note` | Sentences about the replacements | Added to the parse-only instructions after the replacements have run |
| `whisper-dvr-llm-backend` | `claude-code` | Which LLM or harness runs the skill |
| `whisper-dvr-llm-model` | `nil` | Model name, or nil for the backend default |
| `whisper-dvr-llm-default-models` | Sonnet 5.5 and llama3.1 | Per-backend fallback models |
| `whisper-dvr-llm-api-url` | `nil` | Endpoint for the HTTP backends |
| `whisper-dvr-llm-api-key` | `nil` | String, function, or nil for environment and auth-source |
| `whisper-dvr-llm-skill-name` | `"transcript-parser"` | Skill the harness is asked to run |
| `whisper-dvr-llm-skill-file` | `~/.claude/skills/transcript-parser/SKILL.md` | Skill text for the other backends |
| `whisper-dvr-llm-region-skill-name` | `"latex-parse-only"` | Skill used by `whisper-dvr-llm-process-region` |
| `whisper-dvr-llm-region-skill-file` | `~/.claude/skills/latex-parse-only/SKILL.md` | Region skill text for the other backends |
| `whisper-dvr-llm-parse-only-default-instructions` | Condensed copy of the skill | Fallback when the region skill file is missing |
| `whisper-dvr-llm-region-verify` | `t` | Reject a region result whose words differ from the raw text |
| `whisper-dvr-llm-claude-program` | `"claude"` | Path to Claude Code |
| `whisper-dvr-llm-claude-args` | `--output-format text --tools Skill --allowedTools Skill --no-session-persistence --strict-mcp-config` | Extra CLI arguments. The default isolates each job from earlier transcripts and from MCP servers |
| `whisper-dvr-llm-claude-set-env` | `("CLAUDE_CODE_DISABLE_AUTO_MEMORY=1")` | Variables set for the Claude Code process, so auto memory stays off |
| `whisper-dvr-llm-claude-unset-env` | `("ANTHROPIC_API_KEY")` | Variables removed so Claude Code uses your Pro or Max login |
| `whisper-dvr-llm-claude-embed-skill` | `nil` | Also pass the skill text with `--append-system-prompt` |
| `whisper-dvr-llm-command` | `("ollama" "run" "%m")` | Command for the `command` backend |
| `whisper-dvr-llm-function` | `nil` | Function for the `function` backend |
| `whisper-dvr-llm-insert-method` | `replace` | `replace`, `append`, or `buffer` |
| `whisper-dvr-llm-timeout` | `900` | Seconds before a request is abandoned |
| `whisper-dvr-llm-max-tokens` | `16000` | Output token limit for the HTTP backends |
| `whisper-dvr-llm-temperature` | `nil` | Sampling temperature, or nil for the server default |
| `whisper-dvr-llm-wait-message` | "Please wait, the LLM is parsing the transcript. ..." | Echo-area notice while the LLM works, or nil for none |
| `whisper-dvr-llm-progress` | `t` | Show a progress bar with the estimated time left in the mode line while the LLM works |
| `whisper-dvr-llm-progress-position` | `right` | `right` shows the bar with the other global entries, `left` puts it at the left end of the mode line, and `window` shows it in a one-line window at the bottom of the frame |
| `whisper-dvr-llm-progress-bar-width` | `12` | Number of characters between the brackets of the bar |
| `whisper-dvr-llm-progress-update-interval` | `1.0` | Seconds between updates of the bar |
| `whisper-dvr-llm-progress-initial-overhead` | `20.0` | Start-up seconds assumed before any run has been timed |
| `whisper-dvr-llm-progress-initial-rate` | `8.0` | Seconds per 1000 characters assumed before any run has been timed |
| `whisper-dvr-llm-progress-history-length` | `12` | Timed runs kept for each backend, model, and skill |
| `whisper-dvr-llm-progress-history-file` | `whisper-dvr-llm-timings.eld` in your Emacs directory | File that keeps the timed runs between sessions, or nil to start over in each session |
| `whisper-dvr-llm-after-process-hook` | `nil` | Functions called with the bounds of the inserted result |

## Automatic Deletion of Processed Recordings

Before version 0.7.0 the end of a session had three steps.
You transcribed the recording, you deleted it from the DVR, and you ejected the DVR.
Version 0.7.0 can fold the middle step into the first.
When `whisper-dvr-auto-delete-audio` is non-nil, whisper-dvr removes the audio file from the DVR as soon as its processing has succeeded, so the next step is `M-x whisper-dvr-eject`.

Think of the recording as a library book on loan.
It goes back to the shelf only after you finish every chapter you asked for.
When the LLM runs, the last chapter is the parsed transcript.
If it doesn't, the last chapter is the raw transcript.

### Turning it on

```elisp
(setq whisper-dvr-auto-delete-audio 'after-processing)
;; Free the space on the recorder at once instead of using the trash.
(setq whisper-dvr-auto-delete-method 'delete)
```

`M-x whisper-dvr-toggle-auto-delete` turns the feature on or off for the current session.
With a prefix argument, you can pick the timing from a list.

### When the recording is removed

| `whisper-dvr-auto-delete-audio` | LLM post-processing off | LLM post-processing on |
|---------------------------------|-------------------------|------------------------|
| `nil` (default) | Kept | Kept |
| `after-processing` | Removed after the raw transcript is inserted | Removed after the parsed LaTeX is delivered. Kept if the LLM fails, times out, or is canceled |
| `after-transcription` | Removed after the raw transcript is inserted | Removed after the raw transcript is inserted, even if the LLM later fails |

### Safety rules

- Only files inside a DVR location are removed. These locations are `whisper-dvr-directory`, `whisper-dvr-sd-card-directory`, `whisper-dvr-internal-memory-directory`, and the entries in `whisper-dvr-volume-mount-points`. A copy of a recording kept anywhere else is never touched.
- An empty transcript keeps the file.
- A whisper.el run for a different file, such as a live dictation started in the meantime, keeps the file.
- With `after-processing`, the file stays when LLM post-processing was requested but could not start, for example because Emacs cannot find `claude`.
- Automatic deletion applies to the interactive commands `whisper-dvr` and `whisper-dvr-transcribe-file`. Batch and automatic transcription on device connection do not delete files.

### How the file is removed

`whisper-dvr-auto-delete-method` decides.
The value `default` follows `whisper-dvr-use-trash`, `trash` always uses the trash, and `delete` removes the file permanently.
Depending on how Emacs moves files to the trash on your system, a recording trashed from a removable volume may stay on that volume in a hidden trash folder and keep using space on the recorder.
Choose `delete` when you want the space back at once.

`whisper-dvr-auto-delete-hook` runs after each removal and provides the path to the removed file, making it a convenient place to log what was deleted.

| Variable | Default | Purpose |
|----------|---------|---------|
| `whisper-dvr-auto-delete-audio` | `nil` | When to remove a processed recording from the DVR |
| `whisper-dvr-auto-delete-method` | `default` | `default`, `trash`, or `delete` |
| `whisper-dvr-auto-delete-hook` | `nil` | Functions called with the path of each removed recording |

## Text Replacements

Speech recognition makes the same mistakes again and again.
It writes "settle cassin" for zettelkasten and "abernishio" for *ab initio*, and it leaves every contraction in place.
Version 0.8.0 fixes these errors before the LLM sees the transcript, so it leaves less editing for the end.
The rules come from the CSV file that the Voice-In Plus Chrome extension exports, with the trigger in the first column and the replacement in the second.

Think of the step as a proofreader with a phrase book.
The proofreader reads one word at a time, always tries the longest phrase in the book first, and never rereads a correction, so one replacement cannot set off another.

### Why only some rules are applied

A Voice-In table mixes corrections with dictation commands.
A command fires only when you say it on purpose, but a recording holds whatever you said while driving.
So every rule is sorted into a tier, and only safe tiers are applied.

| Tier | Example trigger | Applied by default |
|------|-----------------|--------------------|
| `contraction` | can't | Yes |
| `correction` | settle cassin | Yes |
| `expansion` | expand saxs | No, add it to `whisper-dvr-replacements-tiers` |
| `command` | insert python code | Never |
| `action` | open pdb | Never |
| `template` | begin day | Never |

A deny list removes corrections whose trigger is an ordinary word, such as `may` → May or `riding` → writing.
The skill script `audit_rules.py` proposes this list from English word frequencies.

### Contractions

Contractions that end in 's or 'd are read from the next word, using the rules of expand-contractions.el.
"I'd like" becomes "I would like", "I'd never seen" becomes "I had never seen", and "he's been" becomes "he has been".
The `contractions.csv` table from expand-contractions.el can be loaded after the Voice-In export.
It holds 248 entries and corrects several Voice-In rules, such as `won't` and `doesn't`.

### Tutorial: turning on text replacements

1. Export your replacements from Voice-In Plus and save the file as `skills/voice-in-replacements/data/replacements.csv`.
2. Build the deny list.

   ```bash
   make skill-data
   ```

3. Read `skills/voice-in-replacements/data/deny.txt` and delete any line whose rule you want to keep.
4. Add the following to your init file.

   ```elisp
   (let ((data "~/6112MooersLabGitHubLabRepos/whisper-dvr/skills/voice-in-replacements/data/"))
     (setq whisper-dvr-replacements-file (concat data "replacements.csv")
           whisper-dvr-replacements-extra-files
           (list (concat data "contractions.csv")
                 (concat data "whisper-extra.csv"))
           whisper-dvr-replacements-deny-file (concat data "deny.txt")))
   ```

5. Run `M-x whisper-dvr` as usual.
   The transcript is corrected before insertion, and the LLM receives the corrected text.

The raw text of every pass is kept in the buffer `*whisper-dvr-replacements*`, which `M-x whisper-dvr-replacements-show-log` displays.
Set `whisper-dvr-replacements-log-file` to keep the same record in a file.

### Text that did not come from the DVR

The same rules work on any text.

- `M-x whisper-dvr-replacements-apply-region` changes the selected text.
- `M-x whisper-dvr-replacements-apply-buffer` changes the whole buffer, or the visible part of a narrowed buffer.
- `M-x whisper-dvr-replacements-apply-file` writes `notes-replaced.txt` beside `notes.txt` and leaves the original alone.

Each command is one undo step.
`whisper-dvr-llm-process-file` also applies the replacements before it calls the LLM, unless `whisper-dvr-replacements-before-llm-commands` is nil.
Since version 0.9.0, `whisper-dvr-llm-process-region` never applies them, because it must leave your words alone.
Since version 0.10.0, `whisper-dvr-llm-replace-and-parse-region` applies them and then adds the headings and index keys without rewriting.

### The Claude skill

`skills/voice-in-replacements` holds a Claude skill with a Python copy of the same engine.
It cleans text that never passes through Emacs, such as a MacWhisper export or a pasted draft.
`make skill-zip` packages it for upload.
Both engines pass the cases in `skills/voice-in-replacements/tests/replacement-cases.tsv` and produce byte-identical output for the full rule set.

### Text replacement settings

| Variable | Default | Purpose |
|----------|---------|---------|
| `whisper-dvr-replacements-enabled` | `t` | Apply the rules to new transcripts |
| `whisper-dvr-replacements-file` | `nil` | The Voice-In Plus CSV export |
| `whisper-dvr-replacements-extra-files` | `nil` | Later rule files, which override earlier ones |
| `whisper-dvr-replacements-deny-file` | `nil` | Triggers that must never fire |
| `whisper-dvr-replacements-tiers` | `(contraction correction)` | Tiers that are applied |
| `whisper-dvr-replacements-context` | `t` | Read 's and 'd contractions from the next word |
| `whisper-dvr-replacements-skip-ambiguous` | `when-llm` | Leave I'd and it's for the LLM when it runs |
| `whisper-dvr-replacements-before-llm-commands` | `t` | Apply the rules in the LLM file command |
| `whisper-dvr-replacements-log` | `t` | Record each pass in `*whisper-dvr-replacements*` |
| `whisper-dvr-replacements-log-file` | `nil` | Also append each record to this file |
| `whisper-dvr-replacements-date-format` | `"%Y-%m-%d"` | Format for the `<date>` code |
| `whisper-dvr-replacements-llm-note` | A short note | Added to the LLM instructions while replacements are active |

## Commands

| Command | Description |
|---------|-------------|
| `whisper-dvr` | List audio files from DVR and transcribe selected file |
| `whisper-dvr-set-directory` | Interactively change the DVR directory |
| `whisper-dvr-set-directory-to-sd-card` | Reset the DVR directory to the SD card |
| `whisper-dvr-set-directory-to-internal-memory` | Reset the DVR directory to the built-in memory |
| `whisper-dvr-transcribe-file` | Transcribe one audio file without the selection menu |
| `whisper-dvr-clear-all-files` | Remove every audio file from the DVR (trash by default) |
| `whisper-dvr-show-raw-transcript` | Show the transcripts exactly as Whisper returned them |
| `whisper-dvr-toggle-auto-delete` | Turn automatic deletion of processed recordings on or off |
| `whisper-dvr-toggle-llm-postprocess` | Turn LLM post-processing of new transcripts on or off |
| `whisper-dvr-llm-select-backend` | Choose the LLM backend and model for this session |
| `whisper-dvr-llm-process-region` | Add topic headings, index keys, and a TODO list to the region without rewriting it |
| `whisper-dvr-llm-replace-and-parse-region` | Apply the text replacements to the region, then add topic headings, index keys, and a TODO list without rewriting it |
| `whisper-dvr-llm-process-file` | Write `FILE_parsed.tex` from a transcript file |
| `whisper-dvr-llm-cancel` | Cancel running LLM requests |
| `whisper-dvr-llm-test-backend` | Send a short sample transcript to check the backend |
| `whisper-dvr-llm-show-log` | Show the command, exit code, stderr, and stdout of each LLM run |
| `whisper-dvr-replacements-apply-region` | Apply the text replacements to the selected text |
| `whisper-dvr-replacements-apply-buffer` | Apply the text replacements to the whole buffer |
| `whisper-dvr-replacements-apply-file` | Write `FILE-replaced.txt` with the replacements applied |
| `whisper-dvr-replacements-reload` | Reread the rule files |
| `whisper-dvr-replacements-audit` | Show tier counts, active rules, and data problems |
| `whisper-dvr-replacements-show-log` | Show the raw text and the replacements of each pass |

### whisper-dvr

Main command for transcription. Lists all audio files in the configured DVR directory with filename, size, and modification time. After selection, calls `whisper-file` from whisper.el to perform transcription.

**Safety checks:**
- Rejects read-only buffers
- Warns if the buffer is not visiting a file

### whisper-dvr-set-directory

Change the DVR directory interactively:

```
M-x whisper-dvr-set-directory RET /new/path/to/dvr RET
```

### whisper-dvr-set-directory-to-sd-card

Reset `whisper-dvr-directory` to `whisper-dvr-sd-card-directory`, which
defaults to the Sony SD card layout
`/Volumes/MEMORY CARD/private/SONY/REC_FILE/FOLDER01`. The command
avoids retyping a long path every time the recordings move to the card.

```
;; Point at the SD card for this session only.
M-x whisper-dvr-set-directory-to-sd-card

;; Point at the SD card and save it as the default.
C-u M-x whisper-dvr-set-directory-to-sd-card
```

A prefix argument writes the value with `customize-save-variable`, so
the SD card remains the default in later sessions. Without the prefix
argument, the change lasts only for the current session, which matches
the behavior of `whisper-dvr-set-directory`.

The directory is set even when the card is not mounted, so the command
can be run before the recorder is plugged in. The message then closes
with `[volume not mounted]` as a reminder.

### whisper-dvr-set-directory-to-internal-memory

The counterpart of the previous command. It resets
`whisper-dvr-directory` to `whisper-dvr-internal-memory-directory` and
takes the same prefix argument for saving the value.

```
M-x whisper-dvr-set-directory-to-internal-memory
```

### whisper-dvr-transcribe-file

Transcribe one audio file without going through the selection menu.
This is the entry point that batch transcription and the automatic
device handlers call, and it is useful on its own when the path is
already known.

```
M-x whisper-dvr-transcribe-file RET /path/to/recording.mp3 RET
```

After `whisper-run` returns, the command runs
`whisper-dvr-transcribe-complete-hook` with the audio path and the
expected transcript path.

### whisper-dvr-clear-all-files

Remove every audio file at the top level of `whisper-dvr-directory`
in one operation. Audio files are identified by the extensions in
`whisper-dvr-file-extensions`. Subdirectories are not descended
into, so layouts that nest recordings under `FOLDER01..FOLDER05` keep
their structure; only the files in the top-level directory are
cleared.

By default, files are moved to the system trash and can be recovered.
Set `whisper-dvr-use-trash` to `nil` to delete permanently. With a
prefix argument, the confirmation prompt is skipped.

```
;; Move every file to the trash, after confirming the count.
M-x whisper-dvr-clear-all-files

;; Skip the confirmation prompt (use with care).
C-u M-x whisper-dvr-clear-all-files
```

The command always reports the number of files processed when it
finishes.

## Testing

The package includes a comprehensive ERT test suite in `whisper-dvr-test.el` and `whisper-dvr-replacements-test.el`.
The Claude skill includes a pytest suite in `skills/voice-in-replacements/tests` and requires Python 3 and pytest.

### Tutorial: Running the Test Suite

#### Prerequisites

Ensure you have the package files:
- `whisper-dvr.el`
- `whisper-dvr-test.el`

#### Running Tests from Command Line

Using make (recommended):

```bash
cd /path/to/whisper-dvr

# Run all tests
make test

# Run tests with verbose output
make test-verbose

# Run only the LLM post-processing tests
make test-llm

# Run only the automatic deletion tests
make test-auto-delete

# Run only the raw transcript tests
make test-raw

# Run only the LLM progress bar tests
make test-progress

# Run the text replacement tests in Emacs Lisp and in Python
make test-replacements
```

#### Running Tests from Emacs

1. Load the test file:

```elisp
(load-file "/path/to/whisper-dvr-test.el")
```

2. Run all tests:

```
M-x ert RET t RET
```

3. Run specific test categories:

```
;; Run only unit tests for the main function
M-x ert RET whisper-dvr-test-rejects RET

;; Run integration tests
M-x ert RET whisper-dvr-test-integration RET
```

#### Understanding Test Output

Successful run:
```
Running 20 tests (2024-01-15 10:30:00)
   passed  20/20  whisper-dvr-test-edge-case-zero-size-file (0.001 sec)

Ran 20 tests, 20 results as expected (2024-01-15 10:30:01)
```

Failed test example:
```
F whisper-dvr-test-default-directory
    Test failed: ((should (stringp whisper-dvr-directory))
                  :value nil)
```

#### Test Categories

| Category | Tests | Description |
|----------|-------|-------------|
| Custom Variables | 2 | Default values of configuration options |
| List Audio Files | 4 | File listing and filtering |
| Format File Entry | 3 | Display formatting |
| Set Directory | 2 | Directory configuration |
| Location Shortcuts | 9 | SD card and internal memory shortcuts |
| Device Detection | 8 | Volume names, mount cache, and notifications |
| Transcribe File | 2 | Single-file transcription entry point |
| Main Function | 3 | Core functionality |
| Clear All Files | 9 | Bulk clearing of audio files |
| Integration | 4 | End-to-end workflows |
| Edge Cases | 3 | Unusual inputs |
| LLM Post-Processing | 50 | Settings, request building, response parsing, delivery, subprocess runs, timeouts, and the whisper.el hook flow |
| LLM Progress Bar | 39 | The time estimate, the bar text on schedule and past the estimate, the mode line entry, the left position, the bottom window, the timing history and its file, and cleanup after failure and cancel |
| Automatic Deletion | 14 | DVR location check, deletion method, the stage that triggers removal, the whisper.el and LLM hook flows, and the toggle |
| Text Replacements | 20 | CSV parsing, tiers, the shared cases, context rules for contractions, the cache, the region, buffer, and file commands, the log, and the whisper.el hook |

#### Running Linting Checks

```bash
# Run all linting
make lint

# Run package-lint only
make lint-package

# Run checkdoc only
make lint-checkdoc
```

#### Continuous Integration

For CI/CD pipelines, use:

```bash
make check
```

This runs byte-compilation, linting, the ERT tests, and the Python tests in sequence.

## File Structure

```
whisper-dvr/
├── whisper-dvr.el          # Main package file
├── whisper-dvr-replacements.el       # Text replacement engine
├── whisper-dvr-test.el     # ERT test suite
├── whisper-dvr-replacements-test.el  # Text replacement tests
├── skills/voice-in-replacements/     # Claude skill with the Python engine
├── skills/latex-parse-only/          # Skill for the region command
├── whisper-dvr.texi        # Texinfo documentation source
├── whisper-dvr.info        # Compiled Info manual (generated)
├── images/                 # Screenshots and animations for this file (CC BY 4.0)
├── Makefile                # Build and test automation
├── README.md               # This file
└── LICENSE                 # GPL-3.0 license
```

## Troubleshooting

### LLM post-processing skipped

A warning that begins with "LLM post-processing skipped" means the backend could not run, so the plain transcription proceeded without it.
The usual cause is that Emacs cannot find `claude`, `curl`, or the command in `whisper-dvr-llm-command` because Emacs did not inherit your shell PATH.
Set `whisper-dvr-llm-claude-program` to a full path, or install the exec-path-from-shell package.

### Region result rejected

The message "raw text kept because the prose changed at word N" means the model edited, dropped, or added prose, so the result was not inserted.
The rejected result is in `*whisper-dvr-llm*`.
Compare it with your text, then run `M-x whisper-dvr-llm-process-region` again.
The same message appears in the DVR workflow when `whisper-dvr-llm-keep-prose` is non-nil.
The transcript in your buffer then already has the text replacements, so `M-x whisper-dvr-llm-process-region` is the right command for the second try.
Repeated rejections usually mean Claude Code did not load the skill.
Confirm that `~/.claude/skills/latex-parse-only/SKILL.md` exists, or run `make install-skills`.

### LLM post-processing failed

The raw transcript stays in the buffer, and the message names the cause.
"Credit balance is too low" from the `claude-code` backend means Claude Code billed an API key instead of your Pro or Max subscription.
Claude Code prefers `ANTHROPIC_API_KEY` whenever that variable is set.
By default, ` whisper-dvr' removes it from the Claude Code process environment (see `whisper-dvr-llm-claude-unset-env`), so a fresh `make compile` and a restart fix this error.
Confirm in a terminal that `claude` is logged in with your subscription by running `claude /login` once.

`M-x whisper-dvr-llm-show-log` shows the full command, the exit code, and both output streams of every run.
Claude Code in print mode writes many of its errors, such as an expired login, to standard output, and the log captures them.
`M-x whisper-dvr-llm-test-backend` checks a backend with a two-sentence sample before you transcribe a long recording.
An HTTP 401 means the API key is wrong.
An HTTP 404 from a local server usually means that the model named in `whisper-dvr-llm-model` has not been pulled.
A timeout means the model needed longer than `whisper-dvr-llm-timeout` seconds, which happens with long recordings on small local machines.
An HTTP 400 from the `claude-code` backend with a message such as "tools.3.custom.input_schema: input_schema does not support oneOf, allOf, or anyOf at the top level" means that an MCP server or connector configured for Claude Code publishes a tool that the API rejects.
The transcript is not at fault.
Version 0.8.2 passes `--strict-mcp-config` by default, so no MCP server is loaded.
If your init file sets `whisper-dvr-llm-claude-args`, add that flag to your value.
Run `M-x whisper-dvr-llm-process-region` on the raw text to try again.

### Transcript contains earlier recordings

The inserted text holds material from recordings that were transcribed earlier in the same Emacs session.
Find out first where the old text enters.

Run `C-u M-x whisper-dvr` once to skip the LLM, or dictate with `M-x whisper-run`, and look at the raw text.
Raw Whisper output from several runs has a recognizable shape.
Each run is on its own line, every line after the first begins with a space, and a line often ends with a marker such as `[BLANK_AUDIO]`.

**The raw transcript holds earlier recordings.**
The cause is inside Emacs, and it also affects plain dictation with whisper.el.
whisper.el collects the output of each run in a buffer named `*whisper-stdout*` and kills that buffer when the run ends.
If the kill fails, each new run is appended to the old text, and the whole stack is inserted.
Think of a beaker that is supposed to be emptied after each sample.
Someone has taped a "do not discard" label on it, so each new sample is poured on top of the old ones.

Confirm the cause with `M-:` after a run.

```elisp
;; Non-nil means the buffer survived the run.
(get-buffer "*whisper-stdout*")

;; An error or nil means that something blocks the kill.
(with-current-buffer "*whisper-stdout*"
  (run-hook-with-args-until-failure 'kill-buffer-query-functions))
```

One known cause is the combination of perspective.el with a session manager such as easysession or desktop.el.
perspective.el keeps its perspectives in a hash table that is stored in the frame parameter `persp--hash`.
A session file cannot hold a hash table, so the placeholder string "Unprintable entity" is saved in its place and restored at the next startup.
perspective.el then finds a string where it expects a hash table, and every attempt to kill a normally named buffer fails with the error `Wrong type argument: hash-table-p, "Unprintable entity"`.
The same error can appear from unrelated packages, because buffer killing is broken for all of them.

Keep the perspective.el frame parameters out of the session file.
Add the following to your init file before the session manager is set up, and restart Emacs.

```elisp
;; perspective.el keeps live objects in frame parameters.  A session
;; file cannot hold them, so do not save or restore them.
(require 'frameset)
(dolist (param '(persp--hash persp--curr persp--last
                 persp--recursive persp--modestring))
  (setf (alist-get param frameset-filter-alist) :never))
```

After the restart, `(hash-table-p (frame-parameter nil 'persp--hash))` should return `t`, and `(get-buffer "*whisper-stdout*")` should return `nil` after a run.

If you cannot find what blocks the kill, the following advice empties the buffer before each run.
It treats the symptom and leaves the cause in place.

```elisp
(defun my/whisper-clear-stdout (&rest _)
  "Empty the whisper.el output buffer before a new transcription."
  (when-let* ((buf (get-buffer "*whisper-stdout*")))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)))))

(with-eval-after-load 'whisper
  (advice-add 'whisper--transcribe-audio :before #'my/whisper-clear-stdout))
```

**The raw transcript is correct, and only the parsed text holds earlier recordings.**
The cause is then on the Claude Code side, where auto memory, the file tools, or an MCP server bring old transcripts into the new session.
Version 0.8.2 prevents this by default.
If your init file sets `whisper-dvr-llm-claude-args`, or if you run an older version, apply the settings in [Keeping earlier transcripts out of the result](#keeping-earlier-transcripts-out-of-the-result).

### DVR Directory Not Found

**Error:** `DVR directory does not exist: /Volumes/IC RECORDER/...`

**Solution:** Check that your DVR is connected and mounted, then update the path:

```
M-x whisper-dvr-set-directory RET /correct/path RET
```

### No Audio Files Found

**Error:** `No audio files found in ...`

**Solution:** Verify your DVR stores files in a supported format, or add extensions:

```elisp
(add-to-list 'whisper-dvr-file-extensions "wma")
```

### Buffer is Read-Only

**Error:** `Current buffer is read-only; cannot insert transcription`

**Solution:** Switch to a writable buffer or toggle read-only mode:

```
M-x read-only-mode RET
```

## Contributing

Contributions are welcome! Please follow these steps:

1. Fork the repository
2. Create a feature branch: `git checkout -b feature/my-feature`
3. Make your changes
4. Run tests: `make check`
5. Commit with a descriptive message
6. Push to your fork
7. Open a pull request

### Code Style

- Follow Emacs Lisp conventions
- Include docstrings for all public functions
- Add tests for new functionality
- Run `make lint` before submitting

## License

This project is licensed under the GNU General Public License v3.0. See the [LICENSE](LICENSE) file for details.

## Acknowledgments

- [whisper.el](https://github.com/natrys/whisper.el) for Whisper integration in Emacs
- [OpenAI Whisper](https://github.com/openai/whisper) for the transcription model
- [whisper.cpp](https://github.com/ggerganov/whisper.cpp) for the efficient C++ implementation

## Status

Runs on macOS. Not tested on Windows or Linux.

Has not been deposited in MELPA yet.
I intend to do so soon.

## Update history

|Version      | Changes                                                                                                                                                                         | Date                 |
|:-----------|:------------------------------------------------------------------------------------------------------------------------------------------|:--------------------|
| Version 0.1.0 |   Added badges, funding, and update table.  Initial commit.                                                                              | 1/30/2026  |
| Version 0.2.0 | Added functions to delete selected files or bulk delete old files from DVR's memory.         | 2/??/2026  |
| Version 0.3.0 | Added a function to eject the DVR in an operating system-specific manner.      | 2/24/2026 |
| Version 0.4.0 | Added `whisper-dvr-clear-all-files` for one-step removal of every audio file on the DVR, with trash support and a no-confirm prefix argument. Added nine ERT tests covering the new command. | 5/8/2026 |
| Version 0.5.0 | Added `whisper-dvr-set-directory-to-sd-card` and `whisper-dvr-set-directory-to-internal-memory`, which switch the recording location without retyping a path, plus a prefix argument that saves the choice. Defined four functions and four variables that were called but never defined, so background monitoring, automatic transcription, and mobile sync no longer fail with a void-function error. Fixed the `let` that needed to be `let*` in `whisper-dvr-list-remote-devices`, the duplicate Dropbox token prompt, and the discarded reason in the failure notification. `make compile` and `checkdoc` now run clean, and the suite grew from 31 tests to 50. | 9/9/2026 |
| Version 0.6.0 | Added optional LLM post-processing of transcripts with the transcript-parser skill. New settings choose whether to post-process and which LLM runs the skill, including Claude Code as a harness, the Anthropic API, local models behind an OpenAI-compatible server such as Ollama, any command-line tool, or an Emacs Lisp function. New commands process a region or a transcript file, toggle the feature, switch the backend, and cancel requests. The suite grew from 50 tests to 91. | 10/4/2026 |
| Version 0.7.0 | Added optional automatic deletion of each recording from the DVR after it has been processed, which removes the manual deletion step before ejecting the recorder. The new option `whisper-dvr-auto-delete-audio` removes the file after the last requested stage succeeds or right after the raw transcript is inserted. `whisper-dvr-auto-delete-method` chooses the trash or permanent deletion, and `whisper-dvr-toggle-auto-delete` switches the feature for a session. Only files on the DVR are ever removed. The suite grew from 91 tests to 105. | 11/1/2026 |
| Version 0.8.0 | Added text replacements from a Voice-In Plus export in the new library `whisper-dvr-replacements.el`. Each transcript is corrected after whisper.el finishes and before the LLM runs. Rules are sorted into tiers so that dictation commands never fire, a deny list blocks ordinary words, and contractions ending in 's or 'd are read from the next word. The contractions.csv table from expand-contractions.el loads as an override layer. New commands apply the rules to a region, a buffer, or a file. A companion Claude skill, voice-in-replacements, applies the same rules outside Emacs with byte-identical output. The suite grew from 105 tests to 125. | 11/1/2026 |
| Version 0.8.1 | Isolated each Claude Code job so that text from earlier recordings cannot reach the parsed transcript. The default `whisper-dvr-llm-claude-args` now adds `--tools Skill` and `--no-session-persistence`, and the new option `whisper-dvr-llm-claude-set-env` turns off Claude Code auto memory for these jobs only. Added three ERT tests for the new defaults. | 11/17/2026 |
| Version 0.8.2 | Added `--strict-mcp-config` to the default `whisper-dvr-llm-claude-args`, so a Claude Code job loads no MCP servers. A server with a tool schema that the API rejects no longer makes the job fail with an HTTP 400 error, and a file system server can no longer read older transcripts. Added one ERT test and a troubleshooting entry. | 11/17/2026 |
| Version 0.9.0 | `whisper-dvr-llm-process-region` now runs the new latex-parse-only skill, which divides the text into `\subsubsection` blocks by topic and adds `\index` keys and a TODO list without rewriting the prose. The command no longer applies the text replacements first, and a new word-for-word check rejects any result that changed, dropped, or invented prose, keeping the raw text in place. New options `whisper-dvr-llm-region-skill-name`, `whisper-dvr-llm-region-skill-file`, `whisper-dvr-llm-parse-only-default-instructions`, and `whisper-dvr-llm-region-verify`, and a new `make install-skills` target. The suite grew from 132 tests to 141. | 12/2/2026 |
| Version 0.10.0 | Added a path that fixes the words by rule and keeps the prose. With the new option `whisper-dvr-llm-keep-prose`, which is on by default, the DVR workflow runs the text replacements, then the latex-parse-only skill, then the word-for-word check, and a rejected result keeps the transcript and the recording. Ambiguous contractions are expanded by the table on this path. The new command `whisper-dvr-llm-replace-and-parse-region` does the same for text in a buffer. The new option `whisper-dvr-llm-keep-prose-note` tells the model to leave replaced text and LaTeX fragments alone. Set `whisper-dvr-llm-keep-prose` to nil for the transcript-parser behavior of version 0.9.0. The suite grew from 141 tests to 150. | 12/10/2026 |
| Version 0.11.0 | Added a copy of the transcript exactly as Whisper returned it, taken before the text replacements and the LLM run, so that the stages can be compared. The new option `whisper-dvr-raw-transcript` sends the copy to the buffer `*whisper-dvr-raw*` by default, to a file, or to both. New options `whisper-dvr-raw-transcript-buffer-name` and `whisper-dvr-raw-transcript-directory`, the new command `whisper-dvr-show-raw-transcript`, and a new `make test-raw` target. The suite grew from 150 tests to 161. | 12/17/2026 |
| Version 0.12.0 | Added a progress bar in the mode line while the LLM works. The bar shows a spinner, the percent done, and the time that is left. The LLM reports no progress, so the time is estimated from the length of the transcript and from earlier runs, which are timed and kept in `whisper-dvr-llm-timings.eld`. A run that exceeds the estimate switches to a moving block with the elapsed time. New options `whisper-dvr-llm-progress`, `whisper-dvr-llm-progress-bar-width`, `whisper-dvr-llm-progress-update-interval`, `whisper-dvr-llm-progress-initial-overhead`, `whisper-dvr-llm-progress-initial-rate`, `whisper-dvr-llm-progress-history-length`, and `whisper-dvr-llm-progress-history-file`, the new face `whisper-dvr-llm-progress`, and a new `make test-progress` target. Repaired the `test-raw` target, whose missing line continuations stopped every `make` command. The suite grew from 161 tests to 191. | 12/22/2026 |
| Version 0.12.1 | Added the option `whisper-dvr-llm-progress-position`. The value `left` puts the progress bar at the left end of the mode line while the LLM works, for mode lines whose right end is cut off. The default `right` keeps the bar in `global-mode-string`. Added an animation of the progress bar to the README, and a CC BY 4.0 license for the files in `images/`. The suite grew from 191 tests to 195. | 12/22/2026 |
| Version 0.13.0 | Added the value `window` for `whisper-dvr-llm-progress-position`. The progress bar then appears in a one-line side window at the bottom of the frame, between the mode line and the echo area, and the mode line is left alone. The window is removed when the last request ends, and the bar falls back to `global-mode-string` when the window cannot be made. Added a second animation and the required configuration to the README. The suite grew from 195 tests to 200. | 12/22/2026 |

## Sources of funding

- NIH: R01 CA242845
- NIH: R01 AI088011
- NIH: P30 CA225520 (PI: R. Mannel)
- NIH: P20 GM103640 and P30 GM145423 (PI: A. West)
