"""Adapt the checked, MIT-licensed whisper.cpp source in build scratch space.

A batch normally materializes logits only at its final position. A probability
read from position zero can then reflect an earlier turn. Request and use the
actual start-of-transcript position, even after a vocabulary hint. The second
decoder pass is private to a single validated audio frame in radio/listener.cpp.
"""

from pathlib import Path
import hashlib
import sys

SHA = "11a5b65894485c357239d5cdc4bbb407782fadfc9bf23f85927bf8a082957d71"


def single_turn_decoder(sdk, build):
    upstream = Path(sdk) / "src/whisper.cpp"
    if hashlib.sha256(upstream.read_bytes()).hexdigest() != SHA:
        raise ValueError(
            "Recheck prompt, logits and single-segment behavior before changing whisper.cpp"
        )
    data = upstream.read_text()
    encode = "if (!whisper_encode_internal(*ctx, *state, seek, params.n_threads, params.abort_callback, params.abort_callback_user_data))"
    condition = "(samples == nullptr && n_samples == 0 && seek == 0 && params.initial_prompt && params.no_context && params.single_segment)"
    prepare = "                whisper_batch_prep_legacy(state->batch, prompt.data(), prompt.size(), 0, 0);"
    probs = "                    whisper_compute_logprobs(state->logits, n_logits, logprobs);"
    second = "                    whisper_compute_probs(state->logits, n_logits, logprobs, probs);"
    for old, new in (
        (encode, encode.replace("if (", "if (!" + condition + " && ")),
        (
            prepare,
            prepare
            + """
                const size_t tw_sot = prompt.size() - prompt_init.size();
                if (prompt[tw_sot] != whisper_token_sot(ctx)) return -8;
                state->batch.logits[tw_sot] = 1;""",
        ),
        (
            probs,
            """                    auto row = state->logits.begin() + tw_sot * n_logits;
                    std::vector<float> tw_current(row, row + n_logits);
                    whisper_compute_logprobs(tw_current, n_logits, logprobs);""",
        ),
        (second, second.replace("state->logits", "tw_current")),
    ):
        if data.count(old) != 1:
            raise ValueError("Unexpected whisper.cpp integration point")
        data = data.replace(old, new)
    modified = Path(build) / "whisper.cpp"
    modified.write_text(data)
    return modified


if __name__ == "__main__":
    single_turn_decoder(sys.argv[1], sys.argv[2])
