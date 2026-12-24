Audio := [].{
    Song : {
        name : Str,
        bpm : U32,
        bass : List(U32),
        lead : List(U32),
        hihat_step : U32,
    }

    Sample : {
        name : Str,
        path : Str,
        start_ms : F32,
        end_ms : F32,
        gain : F32,
        exclusive : Bool,
        loop : Bool,
    }

    SynthLab : {
        enabled : Bool,
        wave1 : Str,
        freq1 : F32,
        wave2 : Str,
        freq2 : F32,
        phase2 : F32,
        op : Str,
        gain : F32,
    }

    Bank : {
        songs : List(Song),
        samples : List(Sample),
        raw_json : Str,
    }

    none : Bank
    none = { songs: [], samples: [], raw_json: "" }

    bank : List(Song) -> Bank
    bank = |songs| { songs: songs, samples: [], raw_json: "" }

    samples : List(Sample) -> Bank
    samples = |s| { songs: [], samples: s, raw_json: "" }

    bank_with : List(Song), List(Sample) -> Bank
    bank_with = |songs, s| { songs: songs, samples: s, raw_json: "" }

    raw : Str -> Bank
    raw = |json| { songs: [], samples: [], raw_json: json }

    synth_lab : SynthLab -> Bank
    synth_lab = |cfg| {
        songs: [],
        samples: [],
        raw_json: "{\"synth_lab\":{\"enabled\":${bool_json(cfg.enabled)},\"wave1\":\"${cfg.wave1}\",\"freq1\":${cfg.freq1.to_str()},\"wave2\":\"${cfg.wave2}\",\"freq2\":${cfg.freq2.to_str()},\"phase2\":${cfg.phase2.to_str()},\"op\":\"${cfg.op}\",\"gain\":${cfg.gain.to_str()}}}",
    }

    song : Str, U32, List(U32), List(U32), U32 -> Song
    song = |name, bpm, bass, lead, hihat_step| { name, bpm, bass, lead, hihat_step }

    wav_loop : Str, Str, F32 -> Sample
    wav_loop = |name, path, gain| {
        name,
        path,
        start_ms: 0.0,
        end_ms: 0.0,
        gain,
        exclusive: True,
        loop: True,
    }

    wav_slice : Str, Str, F32, F32, F32 -> Sample
    wav_slice = |name, path, start_ms, end_ms, gain| {
        name,
        path,
        start_ms,
        end_ms,
        gain,
        exclusive: False,
        loop: False,
    }

    wav_clip : Str, Str, F32, F32, F32, Bool, Bool -> Sample
    wav_clip = |name, path, start_ms, end_ms, gain, exclusive, loop| {
        name,
        path,
        start_ms,
        end_ms,
        gain,
        exclusive,
        loop,
    }

    bool_json : Bool -> Str
    bool_json = |b| if b { "true" } else { "false" }

    encode_u32_list : List(U32), U64, Str -> Str
    encode_u32_list = |nums, idx, acc|
        match List.get(nums, idx) {
            Ok(n) => {
                s = U32.to_str(n)
                next = if idx == 0 { s } else { "${acc},${s}" }
                encode_u32_list(nums, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_songs : List(Song), U64, Str -> Str
    encode_songs = |songs, idx, acc|
        match List.get(songs, idx) {
            Ok(s) => {
                bass_json = encode_u32_list(s.bass, 0, "")
                lead_json = encode_u32_list(s.lead, 0, "")
                entry = "\"${s.name}\":{\"bpm\":${U32.to_str(s.bpm)},\"bass\":[${bass_json}],\"lead\":[${lead_json}],\"hihat_step\":${U32.to_str(s.hihat_step)}}"
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_songs(songs, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_samples : List(Sample), U64, Str -> Str
    encode_samples = |items, idx, acc|
        match List.get(items, idx) {
            Ok(s) => {
                entry = "\"${s.name}\":{\"path\":\"${s.path}\",\"start_ms\":${s.start_ms.to_str()},\"end_ms\":${s.end_ms.to_str()},\"gain\":${s.gain.to_str()},\"exclusive\":${bool_json(s.exclusive)},\"loop\":${bool_json(s.loop)}}"
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_samples(items, idx + 1, next)
            }
            Err(_) => acc
        }

    to_json : Bank -> Str
    to_json = |b|
        if !Str.is_empty(b.raw_json) {
            b.raw_json
        } else {
            has_songs = List.len(b.songs) > 0
            has_samples = List.len(b.samples) > 0
            if !has_songs and !has_samples {
                ""
            } else if has_songs and has_samples {
                songs_json = encode_songs(b.songs, 0, "")
                samples_json = encode_samples(b.samples, 0, "")
                "{\"songs\":{${songs_json}},\"samples\":{${samples_json}}}"
            } else if has_songs {
                songs_json = encode_songs(b.songs, 0, "")
                "{\"songs\":{${songs_json}}}"
            } else {
                samples_json = encode_samples(b.samples, 0, "")
                "{\"samples\":{${samples_json}}}"
            }
        }
}
