# Third-party parts

Purrsay's downloads include these programs, each under its own licence:

| Part | Used for | Licence |
|---|---|---|
| [whisper.cpp](https://github.com/ggml-org/whisper.cpp) (whisper-cli, whisper-server) | listening | MIT |
| [llama.cpp](https://github.com/ggml-org/llama.cpp) (llama-server) | tidy-up on your computer | MIT |
| [Piper](https://github.com/rhasspy/piper) 2023.11.14-2 (Windows and Linux; the Mac uses the voices built into macOS) | reading back | MIT |
| [espeak-ng](https://github.com/espeak-ng/espeak-ng) (inside Piper) | pronunciation | GPL-3.0 |
| [ONNX Runtime](https://github.com/microsoft/onnxruntime) (inside Piper) | running the voices | MIT |
| [Node.js](https://nodejs.org) | the local helper | MIT (see runtime/node/LICENSE) |
| [Inno Setup](https://jrsoftware.org/isinfo.php) (Windows installer only) | installing and removing Purrsay | Inno Setup licence |

Downloaded on first run from Hugging Face (not included in the download; pinned versions in `app/models.json`):

| File | Used for | Licence |
|---|---|---|
| Whisper `ggml-small.en.bin`, `ggml-base.en.bin` ([ggerganov/whisper.cpp](https://huggingface.co/ggerganov/whisper.cpp), from OpenAI Whisper) | listening | MIT |
| `qwen2.5-1.5b-instruct-q4_k_m.gguf` ([Qwen/Qwen2.5-1.5B-Instruct-GGUF](https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF)) | tidy-up on your computer | Apache-2.0 |
| Piper voices `en_US-kristin-medium`, `en_US-bryce-medium` ([rhasspy/piper-voices](https://huggingface.co/rhasspy/piper-voices)), Windows and Linux only | reading back | voice data in the public domain; models MIT |

The optional Claude tidy-up uses Claude Code, which you install and sign in to yourself under Anthropic's terms;
Purrsay does not include it. When you choose it, the text (never the audio) is sent to Anthropic to be tidied.
