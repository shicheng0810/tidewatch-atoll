// One short in-memory utterance per request. This process has no microphone API.
// Input is a uint32 LE header (24-bit PCM16 byte count, 8-bit fixed mode), then samples.
// stdout contains one UTF-8 line per response. Never log a waveform or transcript.
#include "whisper.h"
#if defined(_WIN32)
#include <fcntl.h>
#include <io.h>
#endif
#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <cstring>
#include <memory>
#include <string>
#include <vector>
#include <thread>
#if defined(__x86_64__)
#include <cpuid.h>

// Query only whether the fast math kernel is supported. The OS must save
// XMM/YMM state as well. No processor identifiers enter the class server.
static bool fast_math_available() {
    unsigned a, b, c, d;
    const unsigned required = bit_AVX | bit_OSXSAVE | bit_FMA | bit_F16C;
    if (!__get_cpuid(1, &a, &b, &c, &d) || (c & required) != required) return false;
    __asm__ volatile("xgetbv" : "=a"(a), "=d"(d) : "c"(0));
    return (a & 6) == 6 && __get_cpuid_count(7, 0, &a, &b, &c, &d) && (b & bit_AVX2);
}
#endif

// A short answer can start before the browser has filled its pre-roll.
// Extend an observed quiet lead-in to 160 ms for the decoder only. With
// no quiet frame we have no evidence of a boundary (e.g. ongoing music).
// Give Silero exactly the original frame, including its usual margins.
static size_t early_padding(const std::vector<int16_t> &pcm) {
    constexpr size_t frame = WHISPER_SAMPLE_RATE / 50;
    constexpr size_t target = 8 * frame;
    if (pcm.size() > WHISPER_SAMPLE_RATE * 3 / 2) return 0;
    for (size_t start = 0; start < target && start + frame <= pcm.size(); start += frame) {
        int64_t energy = 0;
        for (size_t i = start; i < start + frame; ++i) {
            const int64_t sample = pcm[i];
            energy += sample * sample;
        }
        if (energy > int64_t(frame) * 135 * 135) return start ? target - start : 0;
    }
    return 0;
}

// Short neutral vocabulary for the visible task, never its correct answer.
// A fixed table, no user text. A new request never includes earlier speech.
static const char *context(unsigned mode) {
    static const char *labels[] = {
        nullptr,
        "An English class. Pixel, forecasts, storms and clear skies, wind and weather.",
        "Count the days. Zero, one, two, three, four, five, six, seven, eight, nine, ten or more.",
        "Choose a load. No crates, one crate, two crates or three crates of oil.",
        "Fishing. Take it, pass, signal or let it go.",
        "Steer to the left, middle or right buoy. Gusty, calm, icy, bright, dark.",
        "Lanterns. Box one, deck three, tow five. Storm or clear.",
        "A probability lesson. Tell Pixel about a forecast and the evidence.",
        "Top, middle, bottom. Jump or stay low.",
        "Please check. Yes or no?",
        "Field notes. Glow, dark, tie, a log, option one, two, three, or not sure.",
        "Tell us what is missing: ice wind, gusty wind, calm wind. Matching nights, sky, examples, chance.",
        "Compare the sky, wind and weather. The sky changed. The wind changed. Same or different.",
        "Weather lab. Sky only, both clues, ten nights, a hundred nights. Dark or glow. Old wind, missing wind. Ready or start over.",
    };
    return mode < sizeof(labels) / sizeof(labels[0]) ? labels[mode] : nullptr;
}

// The neutral reading always comes first. If it sounds like a word
// question, use lesson vocabulary for the other reading, never a list of
// correct answers. This decision is discarded before the next utterance.
static const char *question_context(const std::string &text, unsigned mode) {
    std::string words = text;
    const auto start = words.find_first_not_of(" \t");
    if (start == std::string::npos) return context(mode);
    words.erase(0, start);
    for (char &c : words) if (c >= 'A' && c <= 'Z') c += 'a' - 'A';
    for (const char *lead : {"what does ", "what is ", "what's ", "what do you mean",
                              "what are ", "can you explain ", "is a prediction ",
                              "i don't understand what ", "when you said the chance "}) {
        if (words.rfind(lead, 0) == 0) {
            return "English lesson. What does a word mean? A buoy, to tow, deck, cargo, glow, gusty, calm, "
                   "clues, data, sample, evidence, forecast, model, outcome, guess, likely, probability.";
        }
    }
    return context(mode);
}

static void discard(enum ggml_log_level, const char *, void *) {}

int main(int argc, char **argv) {
#if defined(__x86_64__)
    if (argc == 2 && !std::strcmp(argv[1], "--math")) {
        std::puts(fast_math_available() ? "avx2" : "standard");
        return 0;
    }
#endif
    if (argc < 4 || std::strcmp(argv[2], "en")) return 2;
#if defined(_WIN32)
    // PCM headers and samples contain arbitrary bytes including CR/LF and EOF.
    if (_setmode(_fileno(stdin), _O_BINARY) == -1 ||
        _setmode(_fileno(stdout), _O_BINARY) == -1) return 8;
#endif
    whisper_log_set(discard, nullptr);
    auto config = whisper_context_default_params();
    config.use_gpu = argc < 5 || std::strcmp(argv[4], "cpu") != 0;
    auto vcfg = whisper_vad_default_context_params();
    vcfg.use_gpu=false;
    vcfg.n_threads=1;
    std::unique_ptr<whisper_vad_context,decltype(&whisper_vad_free)> vad(
        whisper_vad_init_from_file_with_params(argv[3],vcfg),whisper_vad_free);
    if(!vad) return 7;
    std::unique_ptr<whisper_context, decltype(&whisper_free)> ctx(
        whisper_init_from_file_with_params(argv[1], config), whisper_free);
    if (!ctx) return 3;
    auto p = whisper_full_default_params(WHISPER_SAMPLING_GREEDY);
    p.language = argv[2];
    // Keep time for the game renderer. Avoid oversubscribing small hosts.
    const int cores = int(std::thread::hardware_concurrency());
    p.n_threads = std::clamp(cores/2, 1, 4);
    p.no_context = true;
    p.no_timestamps = true;
    p.single_segment = true;
    p.print_progress = p.print_realtime = p.print_timestamps = p.print_special = false;
    p.max_tokens = 80;
    p.temperature = p.temperature_inc = 0.0f;
    p.greedy.best_of = 1;
    p.suppress_blank = true;
    p.suppress_nst = true;
    p.audio_ctx = 320;
    std::vector<float> warm(16000, 0.0f);
    if (whisper_full(ctx.get(), p, warm.data(), int(warm.size()))) return 4;
    p.n_threads = std::clamp(cores-1, 1, 4);
#if defined(TW_PAIRED)
    std::puts("ready-paired");
#else
    std::puts("ready");
#endif
    std::fflush(stdout);
    uint32_t bytes;
    while (std::fread(&bytes, 4, 1, stdin) == 1) {
        const auto mode = bytes >> 24;
        bytes &= 0xffffff;
        const unsigned vocabulary = mode & 0x3f;
        const bool paired = (mode & 0x40) != 0;
#if !defined(TW_PAIRED)
        if (paired) return 9;
#endif
        if (vocabulary > 13 || (paired && !vocabulary)) return 10;
        if (bytes < 3200 || bytes > 320000 || bytes % 2) return 5;
        std::vector<int16_t> pcm(bytes/2);
        if (std::fread(pcm.data(), 1, bytes, stdin) != bytes) return 6;
        // Pad very short words and leave headroom for the end of the sentence.
        const size_t lead = early_padding(pcm);
        const size_t original = std::max<size_t>(pcm.size()+4800, 17600);
        std::vector<float> audio(original + lead, 0.0f);
        for (size_t i=0; i<pcm.size(); ++i) audio[lead + i + 1280] = float(pcm[i]) / 32768.0f;
        p.audio_ctx = std::clamp(int((audio.size()+319)/320)+188, 320, 720);
        // Silero is reset for each utterance. Consecutive 32 ms speech windows
        // are independent of the ASR vocabulary and any previous utterance.
        int span=0, longest=0;
        if (whisper_vad_detect_speech(vad.get(),audio.data()+lead,int(original))) {
            const float *probs=whisper_vad_probs(vad.get());
            for (int j=0; j<whisper_vad_n_probs(vad.get()); ++j) {
                span=probs[j]>.44f ? span+1 : 0;
                longest=std::max(longest,span);
            }
        }
        // The two interpretations are computed now, before reading another
        // frame. Nothing can ask the decoder to revisit an earlier request.
        bool have_features = false;
        const char *second_context = context(vocabulary);
        for (unsigned pass=0; pass < (paired ? 2u : 1u); ++pass) {
            p.initial_prompt = paired && !pass ? nullptr : second_context;
            std::string text;
            float no_voice=1.f, score=0.f;
            int count=0;
            if (longest>=3 && (!pass || have_features) &&
                !whisper_full(ctx.get(), p, pass ? nullptr : audio.data(), pass ? 0 : int(audio.size()))) {
                for (int i=0; i<whisper_full_n_segments(ctx.get()); ++i) {
                    text += whisper_full_get_segment_text(ctx.get(), i);
                    no_voice=std::min(no_voice,whisper_full_get_segment_no_speech_prob(ctx.get(),i));
                    for (int k=0;k<whisper_full_n_tokens(ctx.get(),i);++k) {
                        if (whisper_full_get_token_id(ctx.get(),i,k) >= whisper_token_eot(ctx.get())) continue;
                        score+=std::log(std::max(1e-5f,whisper_full_get_token_p(ctx.get(),i,k)));
                        count++;
                    }
                }
            }
            for (char &c : text) if (c == '\r' || c == '\n' || !c) c = ' ';
            if (text.size() > 900) text.clear();
            if (paired && !pass) second_context = question_context(text, vocabulary);
            if (mode&0x80) std::printf("%d\t%.4f\t%.4f\t",longest,no_voice,count?std::exp(score/count):0.f);
            std::puts(text.c_str());
            have_features = count>0 && !text.empty();
        }
        std::fflush(stdout);
        std::fill(pcm.begin(), pcm.end(), 0);
        std::fill(audio.begin(), audio.end(), 0.0f);
    }
    return 0;
}
