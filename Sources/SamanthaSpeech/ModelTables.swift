/// Every file of the speech models: size, SHA-256 and path, at a fixed commit on Hugging Face. The speech library has
/// no checksums for Parakeet, so these are our own. Each was checked against the checksum Hugging Face lists.
extension ModelFolder {
    /// Speech to text: Parakeet TDT 0.6B v3.
    static let parakeet = ModelFolder(
        name: "parakeet-tdt-0.6b-v3",
        repository: "FluidInference/parakeet-tdt-0.6b-v3-coreml", commit: "7dd20fe6b1797d35f5e3307e8b1732d9a178edfe", path: "",
        table: """
            243 4238c4e81ecd0dc94bd7dfbb60f7e2cc824107c1ffe0387b8607b72833dba350 Decoder.mlmodelc/analytics/coremldata.bin
            554 18647af085d87bd8f3121c8a9b4d4564c1ede038dab63d295b4e745cf2d7fb99 Decoder.mlmodelc/coremldata.bin
            3427 a39e93cd8371b8ded92635c7804fcd0590f0d1dd9415c6d19a0484be073077d9 Decoder.mlmodelc/metadata.json
            13110 ef2a0a281695398a62fde86ac269c68f73d5b578d7ed3b31f2ba91a2d1ea1f35 Decoder.mlmodelc/model.mil
            23604992 48adf0f0d47c406c8253d4f7fef967436a39da14f5a65e66d5a4b407be355d41 Decoder.mlmodelc/weights/weight.bin
            243 42e638870d73f26b332918a3496ce36793fbb413a81cbd3d16ba01328637a105 Encoder.mlmodelc/analytics/coremldata.bin
            485 d48034a167a82e88fc3df64f60af963ab3983538271175b8319e7d5720a0fb86 Encoder.mlmodelc/coremldata.bin
            2921 da24da9cca943fb29d7fa8e376d57fca7cb3aa08ca51b956b0b0e56813f087e9 Encoder.mlmodelc/metadata.json
            959769 ed7b19156ca29fa7dfd6891deb9fda4b0e8893f68597c985d135736546a43808 Encoder.mlmodelc/model.mil
            445187200 e2020f323703477a5b21d7c2d282c403e371afb5962e79877e3033e73ba6f421 Encoder.mlmodelc/weights/weight.bin
            243 26def4bf73dd56d29dee21c8ef97cb8969e62f6120ed1adc91e46828e2737b6c JointDecisionv3.mlmodelc/analytics/coremldata.bin
            521 f5fc08b741400f0088492c9e839418b1e18522f19cba28d361dd030c5f398342 JointDecisionv3.mlmodelc/coremldata.bin
            3453 d9307211b9a37e0f0ac260c7660b1571a3de25841035cfdf9b58fd40425f890f JointDecisionv3.mlmodelc/metadata.json
            11775 be60732943389a047175111a83f8839f3eb39d4803adafa828a0871b2f39818d JointDecisionv3.mlmodelc/model.mil
            12642764 4e0e63d840032f7f07ddb1d64446051166281e5491bf22da8a945c41f6eedb3e JointDecisionv3.mlmodelc/weights/weight.bin
            243 c9beeb989c8d66f8be11df59bc6df277ec76cee404f6865b46243835ef562f6d Preprocessor.mlmodelc/analytics/coremldata.bin
            486 dbde3f2300842c1fd51ef3ff948a0bcffe65ffd2dca10707f2509f32c1d65b1d Preprocessor.mlmodelc/coremldata.bin
            2841 2a98699e22d279dd37fa1d238aeb1c6db1df0d6fad687775324157689d8f3acf Preprocessor.mlmodelc/metadata.json
            28181 4b8518a956450fec57f06c2a21bdffc26973f7f1fa6842fb38fe917f896b6b93 Preprocessor.mlmodelc/model.mil
            491072 129b76e3aeafa8afa3ea76d995b964b145fe83700d579f6ff42c4c38fa0968ea Preprocessor.mlmodelc/weights/weight.bin
            475 97f19ecccd0fdc730d76fb918090fa8bc64bce8ea4ad43715d5e9c2c7350db66 config.json
            151122 7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735 parakeet_v3_vocab.json
            151122 7ec60e05f1b24480736ec0eed40900f4626bce1fa9a60fd700ec7e2a59198735 parakeet_vocab.json
            """)

    /// How English words are pronounced, for Kokoro.
    static let pronunciation = ModelFolder(
        name: "kokoro",
        repository: "FluidInference/kokoro-82m-coreml", commit: "2a6fab11d9a58509115c37b56a82a1b3357893b9", path: "",
        table: """
            243 dbf1767747fdc188222d467a45b04608b396c76c71db3abb18a5fb3680ef9827 G2PDecoder.mlmodelc/analytics/coremldata.bin
            545 607e960f19b4d9a30317a5a11869fcce84b300a909fcab2cc756c0d98e2dacd9 G2PDecoder.mlmodelc/coremldata.bin
            3064 e54e98484fd60d26f22fd3c4e7fe87b0d92a5d2de1f958cc3c4bb36d4ae06a44 G2PDecoder.mlmodelc/metadata.json
            19737 fe647c598e0d9454d360b8ee49a59ae57ca147fc5330863ba84ccb90dce482ad G2PDecoder.mlmodelc/model.mil
            828030 cbaeb4e743359f607ab161af0c6d8a817462fdaec622ee788ef8ef952c5f8214 G2PDecoder.mlmodelc/weights/weight.bin
            243 cf7fbd7e7a65529b2d2bf3941e458a0ab6dff7a298bf48e205a1727c81c26a99 G2PEncoder.mlmodelc/analytics/coremldata.bin
            398 0f14d46ca9fd06c68b4717294575b2b99449e67d40b7a2c56f926bf05cd90b11 G2PEncoder.mlmodelc/coremldata.bin
            2034 c8e0cfd7f494ac1b3662ff8f1914b2b45f79ffb2791724cdc0576981996732e1 G2PEncoder.mlmodelc/metadata.json
            20392 8c617e569f37286b056dad800d862dc145be9a95fa9ed43857bb646ba199d7da G2PEncoder.mlmodelc/model.mil
            694592 6926bcd2827d21fec82839487b987e06f85fd8a6a5bb896bc4f6062461d014ec G2PEncoder.mlmodelc/weights/weight.bin
            1665 295ed64b86c2820cd665b0602ae50c6947c0e82ac643082873e0be87dca282ce g2p_vocab.json
            10444631 6b36ba313202227d6914ad32cd684a0304bd2757e9ec4158ea7bc36ec40e224e us_lexicon_cache.json
            """)

    /// Her voice: Kokoro 82M, the v3 runtime.
    static let kokoro = ModelFolder(
        name: "kokoro-82m-coreml/ANE-v3/8707eee7982d47e7d8010b20af482dff78ef3ca4/en",
        repository: "FluidInference/kokoro-82m-coreml", commit: "8707eee7982d47e7d8010b20af482dff78ef3ca4", path: "ANE-v3",
        table: """
            87461 41e2d90554b89e9d9f5c9f278803ae5cfbd8398a42c2b1c4be0bd98f755ee6c8 decoder/KokoroDecoderPre_100.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 0b758dd755a4fab0c1f4a0a16f302d59e8bb38b2200a8bd29f21acfa61e6547c decoder/KokoroDecoderPre_100.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 45034398ef6aadd3af081e2114a90e7ac01ce6ee5260692ec85dbda7fe7465d5 decoder/KokoroDecoderPre_100.mlpackage/Manifest.json
            87461 cd1fc5ed538f7fb6f57e38dc30c71cbe498344fde764720ec41d8d9b868887ba decoder/KokoroDecoderPre_120.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 7f4ba8ddae5d4b6e73bdd19f2d79489963ab41fc1a57d1606001f3cfe5fe82dc decoder/KokoroDecoderPre_120.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 72d8e9e63859d9df75d74692dd280ffb9f5a106d12f5d25980ab85ecb7a8aefa decoder/KokoroDecoderPre_120.mlpackage/Manifest.json
            87594 063ebadde6b40a05ffc5faef75d69119c3a7e3e45773e05d45ac36b410077c9a decoder/KokoroDecoderPre_140.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 b6fc4a5e50a46c7f14606c0e7d94ded1affce76887f1c93fa44a1eac1eb09fc6 decoder/KokoroDecoderPre_140.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 044a45a90ef2a508a79594c11836959f6cc442fe5b75cfa83531593d0bfae1fd decoder/KokoroDecoderPre_140.mlpackage/Manifest.json
            87594 e45dee9912b7be925af4ebec56ebf0a9d817b9a2567d3045e7e1caebced4a992 decoder/KokoroDecoderPre_160.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 52149a34cb5952ce37f8aacf0502aa0f64fc4f92b1f7c96c7296887d3209c00a decoder/KokoroDecoderPre_160.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 4cae972e9bad11cbc22eb718f56749ccb59b31d53bb3ef62cf2fa6c9a6d2afa6 decoder/KokoroDecoderPre_160.mlpackage/Manifest.json
            87594 f9f1f91ae1c14e32e4a8e6efb187ed0a620b99daa2c8b80018ce3e8a6600a3da decoder/KokoroDecoderPre_180.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 707e95412b95e00a947b32a7feb3c76c68b90a6ac862b2f1f0003b6ab6b1e504 decoder/KokoroDecoderPre_180.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 05d9303de81c0d68272b025e21aca8ba6027bfc31631af6a6d47977329c4b88b decoder/KokoroDecoderPre_180.mlpackage/Manifest.json
            87594 1f85ffa9dce80aee4a24392b41aa41d765e39dd55748b1e0b69df6c1b9d0fa60 decoder/KokoroDecoderPre_200.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 0b758dd755a4fab0c1f4a0a16f302d59e8bb38b2200a8bd29f21acfa61e6547c decoder/KokoroDecoderPre_200.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 97d52d353b1229c955316a14e056688b1d742b27fe5736d3ff4e1fbe2189539a decoder/KokoroDecoderPre_200.mlpackage/Manifest.json
            87594 7078a0fe9a2148883364f47009dee63c773a934099c6451859f76a845cd0ab33 decoder/KokoroDecoderPre_240.mlpackage/Data/com.apple.CoreML/model.mlmodel
            33642176 707e95412b95e00a947b32a7feb3c76c68b90a6ac862b2f1f0003b6ab6b1e504 decoder/KokoroDecoderPre_240.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 1042fd25d08995fcecc28a74feb70852669f2a5edc2cbaecb07d2297218850ad decoder/KokoroDecoderPre_240.mlpackage/Manifest.json
            91074 f9c9e5941e8c23cb69a3ec670470ac3bbeb63c5876999ac2a59d4518aaf908df fast/KokoroAlbert_128.mlpackage/Data/com.apple.CoreML/model.mlmodel
            5718848 36089a39359b800d3e2c60e5e8ac9217d8f2d1010a8b9273192290e621f1fabc fast/KokoroAlbert_128.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 d3fcf7d1450866fd5bd5ce99df6f8a0358619f05896b10ddcbeee31e68d3810e fast/KokoroAlbert_128.mlpackage/Manifest.json
            90614 445dc9bcfa196da380a3b47bf602307cbec01a529b407df4ba31c34ba9980b86 fast/KokoroAlbert_32.mlpackage/Data/com.apple.CoreML/model.mlmodel
            5718848 36089a39359b800d3e2c60e5e8ac9217d8f2d1010a8b9273192290e621f1fabc fast/KokoroAlbert_32.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 7275b5a061ed9a95dfa8b182a553e0e97c64d619000899f14a8d922d75d0b9e8 fast/KokoroAlbert_32.mlpackage/Manifest.json
            90646 8dacdea951068efa8dd1370b4d8b7156fcdcef6c34f0f8d15e4d35070db8e645 fast/KokoroAlbert_64.mlpackage/Data/com.apple.CoreML/model.mlmodel
            5718848 36089a39359b800d3e2c60e5e8ac9217d8f2d1010a8b9273192290e621f1fabc fast/KokoroAlbert_64.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 3a99d60a9b318f65caa4918799e69fe7a1548f15dbf38d0cdc3c95afa6f66561 fast/KokoroAlbert_64.mlpackage/Manifest.json
            357002 e2fadc3aba5d8ff69b2473fcd69e9a4d988d4d6c7ca8c383e5902d2b68338cab fast/KokoroSourceGenerator.mlpackage/Data/com.apple.CoreML/model.mlmodel
            39353848 e4ada8b28c56a4acda6a88e7c6d076aa65a39051841597bc0c4c07a60afe5ac2 fast/KokoroSourceGenerator.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 c33fd43b96f425410f39d1b5b2fb805ddba985b543f04b6fa6b516bc96caeddb fast/KokoroSourceGenerator.mlpackage/Manifest.json
            8340 8c673a8a177056db2a91f214b40ab9033f7a3221bd1be5ef4282c6403cff0de3 fast/native-source.json
            28532 8c832ff9daa04c638ec32e39a3edf795612a63e13ff102181e69a918a2551367 manifest.json
            """)

    /// The parts Kokoro shares with its earlier runtime.
    static let kokoroBase = ModelFolder(
        name: "kokoro-82m-coreml/ANE-v3/8707eee7982d47e7d8010b20af482dff78ef3ca4/en/base",
        repository: "FluidInference/kokoro-82m-coreml", commit: "006395f65025af251858b1ab0a7178a6a1e73f9f", path: "ANE",
        table: """
            92156 1efeed89cf916ee5fd38a7b4aef8d79a6444eef6b5521514c5ab34e7164f36a2 KokoroAlbert.mlpackage/Data/com.apple.CoreML/model.mlmodel
            5718848 36089a39359b800d3e2c60e5e8ac9217d8f2d1010a8b9273192290e621f1fabc KokoroAlbert.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 10df12c725ef649894bb0b6e2094348fc5571c846322889cffc59f2e255241e7 KokoroAlbert.mlpackage/Manifest.json
            76250 894168c950938e0b776f010b4278b1aae65aa1ce3dd8bdfa4c4170ca80362d0d KokoroNoise_v2.mlpackage/Data/com.apple.CoreML/model.mlmodel
            4580160 1102fc2d31dfcfe3de3978a4c78b65202ff8b0a4d55a9304213bd4e8bda66bc2 KokoroNoise_v2.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 143586c48da49b399761e0b40371dba6191d6060a9a238cbbcec7ed81cc35d73 KokoroNoise_v2.mlpackage/Manifest.json
            49183 5b1ec258a17ca6419da5c90c66e147a7c3699ea3ed620c4b0db715f6b3f5aa26 KokoroPostAlbert.mlpackage/Data/com.apple.CoreML/model.mlmodel
            13806464 e4f300a23cc2e05d38680d9fc94681cc722d445076d1d248f83255122ba091c8 KokoroPostAlbert.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 2d0fd3c94d21d690dbad0e96a395cd02dc8dbb4e04f4f814963173973d48ef25 KokoroPostAlbert.mlpackage/Manifest.json
            243 804d7d2e9a8fed345cedb57da61bd27fdd95db22a070cfa7d42ccd4f8e80a443 KokoroProsody_v2.mlmodelc/analytics/coremldata.bin
            421 db8776a4896f690fd254cdb68a4551c168411c9b3fb98219630215bc3c357986 KokoroProsody_v2.mlmodelc/coremldata.bin
            73353 e6acad9f44d70b1dba0aea6a5d25ee4edf68fe8f2933399ee81f70ace61cbc8b KokoroProsody_v2.mlmodelc/model.mil
            8513664 70eea4cd2523992fa1fea840e31ab6f4fdd69c1598e220985a2ae6ea5da1e944 KokoroProsody_v2.mlmodelc/weights/weight.bin
            243 a06e4b91c2b8a8be3ff701558a5f1f6484921f948202663fe6df78f248d42222 KokoroTail_v2.mlmodelc/analytics/coremldata.bin
            392 527271f6df56cc308a5f89374c92108aef7b837ab15f0ba4900d555588dbd905 KokoroTail_v2.mlmodelc/coremldata.bin
            1872 7708ecc145eecf8e3ef5ef8979ea7a4f77d04c8da787454c6d9190e5300fc50b KokoroTail_v2.mlmodelc/metadata.json
            7014 b0b8fd573bac76ba7eb85730eeb25538fc7f1c666ecbf939fd4b3a4ad4495ad7 KokoroTail_v2.mlmodelc/model.mil
            81088 8ede31ec20df7d86a124287ac12d13507651e2a693e9d4f35f0e7f92cba422c7 KokoroTail_v2.mlmodelc/weights/weight.bin
            255741 18481f9531abd0d01cf6fe6b8837b98263e8a63d87db56324d49ed57cc5c75fa KokoroVocoder.mlpackage/Data/com.apple.CoreML/model.mlmodel
            48889920 6d1f96eb50218ab687b12d6d862d2ae854c12b7165c3cd9b6b5cef261ef02ff1 KokoroVocoder.mlpackage/Data/com.apple.CoreML/weights/weight.bin
            617 83fc9c3c356e0c4022f9547519a2e0919d0e0e40727a0829d60bb69212e28855 KokoroVocoder.mlpackage/Manifest.json
            """)

    /// A more precise last step, published later.
    package static let kokoroVocoder = ModelFolder(
        name: "kokoro-82m-coreml/ANE-v3/8707eee7982d47e7d8010b20af482dff78ef3ca4/en/base",
        repository: "FluidInference/kokoro-82m-coreml", commit: "89102029b6d998c48a76a613805905a9704f1055", path: "ANE",
        table: """
            243 adef3747bd00e98eb1835a6d4f5d3255f0e7b8a4fb2c9978fd25f23f164f489b KokoroVocoder_v2.mlmodelc/analytics/coremldata.bin
            628 25bfff2648761222286f9030cd961a617ab877e5e46d7d609645db2496c5e447 KokoroVocoder_v2.mlmodelc/coremldata.bin
            4416 2e7a96ceb2ed6c639117972069a6cca3bc09580de6dfad23e001cc03f2a63913 KokoroVocoder_v2.mlmodelc/metadata.json
            277524 3553255bc5a7a5236518f1a59d5725e4c79a0189b6121af3e39716febbcc4444 KokoroVocoder_v2.mlmodelc/model.mil
            49084224 0a923a2f471764073d584ac9eea41b74f6e92ad39a746b3222121a2aed0eb3aa KokoroVocoder_v2.mlmodelc/weights/weight.bin
            """)
}
