import SamanthaSpeech

await VoiceServer.run(voices: Set(CommandLine.arguments.dropFirst()))
