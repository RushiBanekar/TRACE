[1] Models - Gemini API | Google AI Studio — ai.google.dev
https://ai.google.dev/gemini-api/docs/models

Models - Gemini API | Google AI Studio

# Models

Not sure where to start? Read Choosing a model to compare reasoning depth, speed, and cost across Gemini models, or see Latest Gemini models.

Gemini 4 

Gemini 4 Carbon

 Our strongest reasoning model, built for complex software engineering, multimodal knowledge work, scientific reasoning, and cybersecurity defense. 

- Model code gemini-4-carbon
- Context 1M tokens
- Max output 64K / 1M tokens
- Modalities Text, Image, Audio, Video, PDF

Gemini 4 Neon

 Frontier-level intelligence with fast end-to-end task completion across complex software engineering, knowledge work, and science workflows. 

- Model code gemini-4-neon
- Context 1M tokens
- Max output 64K / 1M tokens
- Modalities Text, Image, Audio, Video, PDF

Gemini 4 Hydrogen

 Brings cutting-edge intelligence to everyone, with speed and efficiency for everyday coding and agentic workflows. 

- Model code gemini-4-hydrogen
- Context 1M tokens
- Max output 64K / 1M tokens
- Modalities Text, Image, Audio, Video, PDF

Gemini 4 Argon

 Our efficient Gemini 4 frontier reasoning model, delivering faster responses and lower token spend per turn compared to Gemini 4 Carbon across complex coding, agentic, math, and science tasks. 

- Model code gemini-4-argon
- Context 1M tokens
- Max output 64K / 1M tokens
- Modalities Text, Image, Audio, Video, PDF

All Gemini 4 models 

| Model | Endpoint |
| --- | --- |
| Gemini 4 Carbon | `gemini-4-carbon` |
| Gemini 4 Neon | `gemini-4-neon` |
| Gemini 4 Hydrogen | `gemini-4-hydrogen` |
| Gemini 4 Argon | `gemini-4-argon` |

Gemini 3 

 spark Gemini 3.8 Flash 

 Our previous-generation Flash model for software engineering, autonomous agents, and complex enterprise workflows. 

 settings_voice Gemini 3.8 Live 

 Default Live API model for most low-latency voice agent experiences without reasoning delays. 

 psychology Gemini 3.8 Live Extended Thinking 

 High-reasoning Live API model for voice interactions, recommended when higher background reasoning is required. 

 graphic_eq Gemini 3.8 Flash TTS 

 Flagship creative text-to-speech model for studio-grade voice fidelity, expressive acting, Voice design, and Voice replication. 

 graphic_eq Gemini 3.8 Flash-Lite TTS 

 Fast, cost-efficient text-to-speech model for high-volume production, real-time voice agent cascades, and Voice replication. 

 spark Gemini 3.6 Flash 

 Our previous-generation Flash model, balancing speed and multimodal capabilities across general agentic and everyday tasks. 

 bolt Gemini 3.5 Flash-Lite 

 Our fastest, most cost-effective 3.5 model for high-throughput execution. 

 bolt Gemini 3.1 Flash-Lite 

 Frontier-class performance rivaling larger models at a fraction of the cost. 

 banana_spark Nano Banana 2.1 

 High-efficiency image generation and editing model with improved visual quality, typography, and multi-turn consistency. 

 banana_spark Nano Banana 2 

 Powerful, high-efficiency image generation and editing, optimized for speed and high-volume use cases. 

 banana_spark Nano Banana 2 Lite 

 Ultra-low latency and cost-effective image generation and editing, designed for high-volume interactive use cases. 

 banana_spark Nano Banana Pro 

 State-of-the-art image generation and editing models for highly contextual native image creation. 

 speech_to_text Gemini 3.5 Transcribe 

 Low-latency speech-to-text model with utterance-based language detection, speaker diarization, and word timestamps. 

 movie_filter Gemini Omni Flash 

 Generate and edit up to 15 seconds of video with native audio, keyframe interpolation, video extension, and character consistency. 

 movie_filter Genie 4 

 Stream real-time, steerable 24 fps interactive worlds with synchronized 48 kHz stereo audio over WebRTC and WebSockets. 

 spark Gemini 3 Flash 

 Frontier-class performance rivaling larger models at a fraction of the cost. 

 translate Gemini 3.5 Live Translate 

 Low-latency, real-time speech to speech translation model that supports 70+ languages. 

 settings_voice Gemini 3.1 Flash Live 

 Legacy Live API preview model. We recommend updating to Gemini 3.8 Live. 

 graphic_eq Gemini 3.1 Flash TTS 

 Legacy TTS preview model. We recommend updating to Gemini 3.8 Flash TTS or Gemini 3.8 Flash-Lite TTS. 

All Gemini 3 models 

| Model | Endpoint |
| --- | --- |
| Gemini 3.8 Flash | `gemini-3.8-flash` |
| Gemini 3.8 Live | `gemini-3.8-live` |
| Gemini 3.8 Live Extended Thinking | `gemini-3.8-live-extended-thinking` |
| Gemini 3.8 Flash TTS | `gemini-3.8-flash-tts` |
| Gemini 3.8 Flash-Lite TTS | `gemini-3.8-flash-lite-tts` |
| Gemini 3.6 Flash | `gemini-3.6-flash` |
| Gemini 3.5 Flash-Lite | `gemini-3.5-flash-lite` |
| Gemini 3.1 Flash-Lite | `gemini-3.1-flash-lite` |
| Nano Banana 2.1 | `gemini-nano-banana-2.1` |
| Nano Banana 2 | `gemini-3.1-flash-image` |
| Nano Banana 2 Lite | `gemini-3.1-flash-lite-image` |
| Nano Banana Pro | `gemini-3-pro-image` |
| Gemini 3.5 Transcribe | `gemini-3.5-transcribe` `gemini-3.5-transcribe-live` |
| Gemini Omni Flash | `gemini-omni-1.2-flash` `gemini-omni-1.1-flash` |
| Gemini 3.1 Pro | `gemini-3.1-pro-preview` |
| Gemini 3 Flash | `gemini-3-flash-preview` |
| Gemini 3.5 Live Translate | `gemini-3.5-live-translate-preview` |
| Gemini 3.1 Flash Live | `gemini-3.1-flash-live-preview` |
| Gemini 3.1 Flash TTS | `gemini-3.1-flash-tts-preview` |

Gemini 2.5 Flash 

`gemini-2.5-flash` is deprecated and is no longer available to select in Google AI Studio (API access to the 2.5 models is limited to existing users). Effective December 1, 2026, all API requests to `gemini-2.5-flash` will automatically route to `gemini-3.5-flash-lite`. Update your model string to `gemini-3.5-flash-lite` and review the Gemini 3.5 Flash-Lite migration guide before December 1, 2026.

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini 2.5 Flash | Our best price-performance model for low-latency, high-volume tasks that require reasoning. | `gemini-2.5-flash` |
| Nano Banana | State-of-the-art native image generation and editing designed for fast, creative workflows. | `gemini-2.5-flash-image` |
| Gemini 2.5 Flash Live | Optimized for real-time conversational agents with sub-second native audio streaming. | `gemini-2.5-flash-native-audio-preview-12-2025` |
| Gemini 2.5 Flash TTS | Controllable text-to-speech audio generation with fine control over style and pacing. | `gemini-2.5-flash-preview-tts` |

Gemini 2.5 Flash-Lite 

 lightbulb 

To ensure reliable performance for everyone, we are limiting access to the 2.5 models to users who have actively used them in the past. `gemini-2.5-flash-lite` is not deprecated and will continue to be served until further notice through the API. For any new projects, use our latest models: Gemini 4 Hydrogen or 3.5 Flash-Lite. This helps us maintain sufficient capacity for both ongoing legacy workflows and new applications.

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini 2.5 Flash-Lite | The fastest and most budget-friendly multimodal model in the 2.5 family. | `gemini-2.5-flash-lite` |

Gemini 2.5 Pro 

`gemini-2.5-pro` is deprecated and is no longer available to select in Google AI Studio (API access to the 2.5 models is limited to existing users). Effective December 1, 2026, all API requests to `gemini-2.5-pro` will automatically route to `gemini-3.8-flash`. Update your model string to `gemini-3.8-flash` and review the Gemini 3.8 Flash migration guide before December 1, 2026.

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini 2.5 Pro | Our most advanced model for complex tasks, featuring deep reasoning and coding capabilities in the 2.5 family. | `gemini-2.5-pro` |
| Gemini 2.5 Pro TTS | High-fidelity speech synthesis optimized for quality in structured workflows like podcasts and audiobooks. | `gemini-2.5-pro-preview-tts` |

Audio models 

This section contains all audio models, including ones that may already be listed in other sections

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini 3.8 Live | The default option for most low-latency voice agent experiences and real-time dialogue without reasoning delays. | `gemini-3.8-live` |
| Gemini 3.8 Live Extended Thinking | Our high-reasoning audio-to-audio model, recommended when higher background reasoning is required during live interactions. | `gemini-3.8-live-extended-thinking` |
| Gemini 3.8 Flash TTS | Flagship creative text-to-speech model for studio-grade voice fidelity, expressive acting, and regional dialects across 130 languages. | `gemini-3.8-flash-tts` |
| Gemini 3.8 Flash-Lite TTS | Fast, cost-efficient text-to-speech model built for high-throughput production workloads across 101 languages. | `gemini-3.8-flash-lite-tts` |
| Gemini 3.1 Flash Live | Legacy audio-to-audio preview model. We recommend updating to Gemini 3.8 Live. | `gemini-3.1-flash-live-preview` |
| Gemini 3.1 Flash TTS | Legacy text-to-speech preview model. We recommend updating to Gemini 3.8 Flash TTS or Gemini 3.8 Flash-Lite TTS. | `gemini-3.1-flash-tts-preview` |
| Gemini 2.5 Flash Live | Our flagship Live API model for low-latency, bidirectional voice and video agents with native audio reasoning. | `gemini-2.5-flash-native-audio-preview-12-2025` |
| Gemini 2.5 Flash TTS | Fast and controllable text-to-speech for low-latency, cost-efficient applications and real-time assistants. | `gemini-2.5-flash-preview-tts` |
| Gemini 2.5 Pro TTS | High-fidelity speech synthesis optimized for quality in structured workflows like podcasts and audiobooks. | `gemini-2.5-pro-preview-tts` |

Generative media models 

This section contains all generative media models, including ones that may already be listed in other sections

| Model | Description | Endpoint |
| --- | --- | --- |
| Nano Banana 2.1 | High-efficiency image generation and editing model with improved visual quality, typography, and multi-turn consistency. | `gemini-nano-banana-2.1` |
| Nano Banana 2 | High-efficiency production-scale visual creation, combining the intelligence of the Gemini 3 series with lightning-fast generation speeds. | `gemini-3.1-flash-image` |
| Nano Banana 2 Lite | Our fastest and cheapest Gemini image model, engineered for velocity and scale where speed and cost are the primary operational constraints. Not optimized for multiple reference inputs or multi-turn sequential editing. | `gemini-3.1-flash-lite-image` |
| Nano Banana Pro | A professional design engine with a reasoning core for studio-quality 4K visuals, complex layouts, and precise text rendering. | `gemini-3-pro-image` |
| Genie 4 | Real-time interactive world generation streaming 24 fps 16:9 video with synchronized 48 kHz stereo audio over WebRTC and WebSockets. | `genie-4` |
| Gemini Omni Flash | Fast video generation and editing up to 15 seconds with native audio, keyframe interpolation, and video extension. | `gemini-omni-1.2-flash` `gemini-omni-1.1-flash` |
| Nano Banana | State-of-the-art native image generation and editing designed for fast, creative workflows. | `gemini-2.5-flash-image` |
| Imagen 4 (Shut down) | Text-to-image model featuring fast and ultra-fast generation (shut down). | `imagen-4.0-generate` |

Music generation models 

This section contains all music generation models, including ones that may already be listed in other sections

| Model | Description | Endpoint |
| --- | --- | --- |
| Lyria 3.5 | Our flagship music generation model, optimized for full-length songs with complex structural coherence. | `lyria-3.5` |
| Lyria 3 Clip | Optimized for generating short musical clips, loops, and previews up to 30 seconds. | `lyria-3-clip-preview` |
| Lyria 3 Pro | Previous generation music generation model for full-length songs. | `lyria-3-pro-preview` |
| Lyria RealTime | High-fidelity music generation model providing granular creative control and real-time streaming capabilities. | `lyria-realtime-exp` |

Tool and agent models 

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini Deep Research | An agentic model that autonomously plans and executes multi-step research across hundreds of sources to produce cited, interactive reports. | `deep-research-preview-04-2026` |
| Gemini Deep Research Max | Maximum comprehensiveness for automated context gathering and synthesis across hundreds of sources. | `deep-research-max-preview-04-2026` |
| Antigravity Agent | A general-purpose managed agent that autonomously plans, reasons, runs code, manages files, and browses the web inside a secure, isolated Linux sandbox. | `antigravity-preview-09-2026` |

Specialized task models 

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini Decision 1 | Fast, calibrated multimodal yes/no, choice, and score decisions with zero output tokens using the Decisions API. | `gemini-decision-1` |
| Gemini Embedding 2 | Our first multimodal embedding model, mapping text, images, video, audio, and PDFs into a unified embedding space for advanced semantic search and RAG systems. | `gemini-embedding-2` |
| Gemini Embedding | High-dimensional vector representations for advanced semantic search, text classification, and RAG systems. | `gemini-embedding-001` |
| Gemini Robotics ER 2 | Embodied reasoning model delivering advanced video understanding, spatial reasoning, multi-step tool orchestration, and multi-robot collaboration for robotics tasks. | `gemini-robotics-er-2-preview` |

Previous models 

 warning 

These models are deprecated and will be shut down soon; migrate to newer models to prevent service interruptions.

| Model | Description | Endpoint |
| --- | --- | --- |
| Gemini Robotics ER 1.6 (Shut down) | Advanced embodied reasoning model that understands physical spaces and plans multi-step tasks for robotic agents with new capabilities like instrument reading, improved spatial and physical reasoning. | `gemini-robotics-er-1.6-preview` |
| Computer Use (Shut down) | A specialized model that can "see" a digital screen and perform UI actions like clicking, typing, and navigating to automate complex browser tasks. | `gemini-2.5-computer-use-preview-10-2025` |
| Gemini 2.0 Flash (Shut down) | Our second generation workhorse model, with next-gen features and improved capabilities, including superior speed, native tool use, and a 1M token context window. | `gemini-2.0-flash` |
| Gemini 2.0 Flash-Lite (Shut down) | Our fastest second generation model, optimized for cost efficiency and low latency. | `gemini-2.0-flash-lite` |
| Gemini 3.1 Flash-Lite Preview (Shut down) | Our most cost-efficient multimodal model, offering the fastest performance for high-frequency, lightweight tasks. | `gemini-3.1-flash-lite-preview` |
| Gemini 3 Pro Preview (Shut down) | Our state-of-the-art reasoning model, with advanced multimodal understanding. | `gemini-3-pro-preview` |

Model version name patterns 

link

Gemini models are available in either stable, preview, latest, or experimental versions.

 lightbulb 

Note: The following list refers to the model string naming convention as of September, 2025. Models released prior to that may have different naming conventions. Refer to the exact model string if you are using an older model.

Stable 

Points to a specific stable model. Stable models usually don't change. Most production apps should use a specific stable model.

For example: `gemini-3.6-flash`.

Preview 

Points to a preview model which may be used for production. Preview models will typically have billing enabled, might come with more restrictive rate limits and will be deprecated with at least 2 weeks notice.

For example: `gemini-2.5-flash-preview-09-2025`.

Latest 

Points to the latest release for a specific model variation. This can be a stable, preview or experimental release. This alias will get hot-swapped with every new release of a specific model variation. A 2-week notice will be provided through email before the version behind latest is changed.

For example: `gemini-flash-latest`.

Experimental 

Points to an experimental model which will typically not be suitable for production use and come with more restrictive rate limits. We release experimental models to gather feedback and get our latest updates into the hands of developers quickly.

Experimental models are not stable and availability of model endpoints is subject to change.

Model deprecations 

For information about model deprecations, visit the Gemini deprecations page.

- Gemini 4 
- All Gemini 4 models 
- Gemini 3 
- All Gemini 3 models 
- Gemini 2.5 Flash 
- Gemini 2.5 Flash-Lite 
- Gemini 2.5 Pro 
- Audio models 
- Generative media models 
- Music generation models 
- Tool and agent models 
- Specialized task models 
- Previous models 
- Model version name patterns 
- Model deprecations
