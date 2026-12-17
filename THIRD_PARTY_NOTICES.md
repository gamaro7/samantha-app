# Third-party notices

Samantha is MIT licensed. It uses the work below under these licences.

| Work | Licence | Used for |
|---|---|---|
| [FluidAudio](https://github.com/FluidInference/FluidAudio) 0.18.7, Fluid Inference | Apache-2.0 | Runs the speech models |
| [text-processing-rs](https://github.com/FluidInference/text-processing-rs) 0.3.4, a port of [NVIDIA NeMo Text Processing](https://github.com/NVIDIA/NeMo-text-processing) | Apache-2.0 | Numbers and dates in speech. Included in FluidAudio |

FluidAudio lists what it includes itself in its [ThirdPartyLicenses](https://github.com/FluidInference/FluidAudio/tree/v0.18.7/ThirdPartyLicenses) folder.

## Models, downloaded on first run

| Model | Licence | Used for |
|---|---|---|
| [Parakeet TDT 0.6B v3](https://huggingface.co/nvidia/parakeet-tdt-0.6b-v3) by NVIDIA, [converted to Core ML](https://huggingface.co/FluidInference/parakeet-tdt-0.6b-v3-coreml) by Fluid Inference | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/) | Speech to text |
| [Kokoro 82M](https://huggingface.co/hexgrad/Kokoro-82M) by hexgrad, [converted to Core ML](https://huggingface.co/FluidInference/kokoro-82m-coreml) by Fluid Inference, with parts from [kokoro-coreml](https://github.com/mattmireles/kokoro-coreml) | Apache-2.0 | The voice |
| [Silero VAD](https://github.com/snakers4/silero-vad) by Silero Team, [converted to Core ML](https://huggingface.co/FluidInference/silero-vad-coreml) by Fluid Inference | MIT | Noticing when someone speaks |

## Test data, not included in the app or this repo

| Work | Licence | Used for |
|---|---|---|
| [LibriSpeech](https://www.openslr.org/12) by Vassil Panayotov, Guoguo Chen, Daniel Povey and Sanjeev Khudanpur | CC BY 4.0 | Speech recognition tests |
