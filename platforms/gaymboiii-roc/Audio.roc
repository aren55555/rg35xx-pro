Audio := [].{
    Song : {
        name : Str,
        bpm : U32,
        bass : List(U32),
        lead : List(U32),
        hihat_step : U32,
    }

    SfxStep : {
        wave : Str,
        freq0 : F32,
        freq1 : F32,
        dur : F32,
        vol : F32,
        delay : F32,
        notes : List(U32),
        gap : F32,
    }

    Sfx : {
        name : Str,
        steps : List(SfxStep),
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

    EngineSynth : {
        enabled : Bool,
        engine : Str,
        rpm : F32,
        throttle : F32,
        boost : F32,
        bov : F32,
        pop : F32,
        limiter : Bool,
        cranking : Bool,
        gain : F32,
    }

    Bank : {
        songs : List(Song),
        sfx : List(Sfx),
        samples : List(Sample),
        raw_json : Str,
    }

    none : Bank
    none = { songs: [], sfx: [], samples: [], raw_json: "" }

    bank : List(Song) -> Bank
    bank = |songs| { songs: songs, sfx: [], samples: [], raw_json: "" }

    samples : List(Sample) -> Bank
    samples = |s| { songs: [], sfx: [], samples: s, raw_json: "" }

    bank_with : List(Song), List(Sample) -> Bank
    bank_with = |songs, s| { songs: songs, sfx: [], samples: s, raw_json: "" }

    full_bank : { songs : List(Song), sfx : List(Sfx), samples : List(Sample) } -> Bank
    full_bank = |cfg| { songs: cfg.songs, sfx: cfg.sfx, samples: cfg.samples, raw_json: "" }

    raw : Str -> Bank
    raw = |json| { songs: [], sfx: [], samples: [], raw_json: json }

    synth_lab : SynthLab -> Bank
    synth_lab = |cfg| {
        songs: [],
        sfx: [],
        samples: [],
        raw_json: "{\"synth_lab\":{\"enabled\":${bool_json(cfg.enabled)},\"wave1\":\"${cfg.wave1}\",\"freq1\":${cfg.freq1.to_str()},\"wave2\":\"${cfg.wave2}\",\"freq2\":${cfg.freq2.to_str()},\"phase2\":${cfg.phase2.to_str()},\"op\":\"${cfg.op}\",\"gain\":${cfg.gain.to_str()}}}",
    }

    round_i32 : F32 -> I32
    round_i32 = |x|
        if x >= 0.0 {
            match (x + 0.5).to_i32_try() {
                Ok(n) => n
                Err(_) => 0
            }
        } else {
            0
        }

    unit_json : F32 -> Str
    unit_json = |v| {
        pct = round_i32(v * 100.0)
        if pct <= 0 {
            "0"
        } else if pct >= 100 {
            "1"
        } else if pct < 10 {
            "0.0${I32.to_str(pct)}"
        } else {
            "0.${I32.to_str(pct)}"
        }
    }

    engine_synth : EngineSynth -> Bank
    engine_synth = |cfg| {
        songs: [],
        sfx: [],
        samples: [],
        raw_json: "{\"engine_synth\":{\"enabled\":${bool_json(cfg.enabled)},\"engine\":\"${cfg.engine}\",\"rpm\":${I32.to_str(round_i32(cfg.rpm))},\"throttle\":${unit_json(cfg.throttle)},\"boost\":${unit_json(cfg.boost)},\"bov\":${unit_json(cfg.bov)},\"pop\":${unit_json(cfg.pop)},\"limiter\":${bool_json(cfg.limiter)},\"cranking\":${bool_json(cfg.cranking)},\"gain\":${unit_json(cfg.gain)}}}",
    }

    song : Str, U32, List(U32), List(U32), U32 -> Song
    song = |name, bpm, bass, lead, hihat_step| { name, bpm, bass, lead, hihat_step }

    sfx : Str, List(SfxStep) -> Sfx
    sfx = |name, steps| { name, steps }

    tone : { wave : Str, freq0 : F32, freq1 : F32, dur : F32, vol : F32, delay : F32 } -> SfxStep
    tone = |t| {
        wave: t.wave,
        freq0: t.freq0,
        freq1: t.freq1,
        dur: t.dur,
        vol: t.vol,
        delay: t.delay,
        notes: [],
        gap: 0.0,
    }

    arp : { wave : Str, notes : List(U32), gap : F32, dur : F32, vol : F32, delay : F32 } -> SfxStep
    arp = |a| {
        wave: a.wave,
        freq0: 0.0,
        freq1: 0.0,
        dur: a.dur,
        vol: a.vol,
        delay: a.delay,
        notes: a.notes,
        gap: a.gap,
    }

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

    encode_sfx_steps : List(SfxStep), U64, Str -> Str
    encode_sfx_steps = |steps, idx, acc|
        match List.get(steps, idx) {
            Ok(st) => {
                entry =
                    if List.len(st.notes) > 0 {
                        notes_json = encode_u32_list(st.notes, 0, "")
                        "{\"wave\":\"${st.wave}\",\"notes\":[${notes_json}],\"gap\":${st.gap.to_str()},\"dur\":${st.dur.to_str()},\"vol\":${st.vol.to_str()},\"delay\":${st.delay.to_str()}}"
                    } else {
                        "{\"wave\":\"${st.wave}\",\"freq0\":${st.freq0.to_str()},\"freq1\":${st.freq1.to_str()},\"dur\":${st.dur.to_str()},\"vol\":${st.vol.to_str()},\"delay\":${st.delay.to_str()}}"
                    }
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_sfx_steps(steps, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_sfx : List(Sfx), U64, Str -> Str
    encode_sfx = |items, idx, acc|
        match List.get(items, idx) {
            Ok(item) => {
                steps_json = encode_sfx_steps(item.steps, 0, "")
                entry = "\"${item.name}\":[${steps_json}]"
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_sfx(items, idx + 1, next)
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

    join_sections : List(Str), U64, Str -> Str
    join_sections = |parts, idx, acc|
        match List.get(parts, idx) {
            Ok(p) => {
                next = if idx == 0 { p } else { "${acc},${p}" }
                join_sections(parts, idx + 1, next)
            }
            Err(_) => acc
        }

    to_json : Bank -> Str
    to_json = |b|
        if !Str.is_empty(b.raw_json) {
            b.raw_json
        } else {
            p0 : List(Str)
            p0 = []
            p1 =
                if List.len(b.songs) > 0 {
                    List.append(p0, "\"songs\":{${encode_songs(b.songs, 0, "")}}")
                } else {
                    p0
                }
            p2 =
                if List.len(b.sfx) > 0 {
                    List.append(p1, "\"sfx\":{${encode_sfx(b.sfx, 0, "")}}")
                } else {
                    p1
                }
            p3 =
                if List.len(b.samples) > 0 {
                    List.append(p2, "\"samples\":{${encode_samples(b.samples, 0, "")}}")
                } else {
                    p2
                }
            if List.len(p3) == 0 {
                ""
            } else {
                "{${join_sections(p3, 0, "")}}"
            }
        }
}
