import Pb

Audio := [].{

    Song : {
        name : Str,
        bpm : U32,
        bass : List(U32),
        lead : List(U32),
        pad : List(U32),
        arp : List(U32),
        style : Str,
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
        synth_lab : [None, Some(SynthLab)],
        engine_synth : [None, Some(EngineSynth)],
    }

    none : Bank
    none = { songs: [], sfx: [], samples: [], synth_lab: None, engine_synth: None }

    bank : List(Song) -> Bank
    bank = |songs| { songs: songs, sfx: [], samples: [], synth_lab: None, engine_synth: None }

    samples : List(Sample) -> Bank
    samples = |s| { songs: [], sfx: [], samples: s, synth_lab: None, engine_synth: None }

    bank_with : List(Song), List(Sample) -> Bank
    bank_with = |songs, s| { songs: songs, sfx: [], samples: s, synth_lab: None, engine_synth: None }

    full_bank : { songs : List(Song), sfx : List(Sfx), samples : List(Sample) } -> Bank
    full_bank = |cfg| { songs: cfg.songs, sfx: cfg.sfx, samples: cfg.samples, synth_lab: None, engine_synth: None }

    synth_lab : SynthLab -> Bank
    synth_lab = |cfg| { songs: [], sfx: [], samples: [], synth_lab: Some(cfg), engine_synth: None }

    engine_synth : EngineSynth -> Bank
    engine_synth = |cfg| { songs: [], sfx: [], samples: [], synth_lab: None, engine_synth: Some(cfg) }

    song : Str, U32, List(U32), List(U32), U32 -> Song
    song = |name, bpm, bass, lead, hihat_step| { name, bpm, bass, lead, pad: [], arp: [], style: "", hihat_step }

    space_song : { name : Str, bpm : U32, bass : List(U32), lead : List(U32), pad : List(U32), arp : List(U32), hihat_step : U32 } -> Song
    space_song = |cfg| {
        name: cfg.name,
        bpm: cfg.bpm,
        bass: cfg.bass,
        lead: cfg.lead,
        pad: cfg.pad,
        arp: cfg.arp,
        style: "space",
        hihat_step: cfg.hihat_step,
    }

    sfx : Str, List(SfxStep) -> Sfx
    sfx = |name, steps| { name, steps }

    # Emit a hardware haptic rumble cue (duration in milliseconds, clamped by host to 25..350ms).
    rumble : U32 -> Str
    rumble = |ms| "rumble:${U32.to_str(ms)}"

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

    encode_song : Song -> List(U8)
    encode_song = |s| {
        b1 = Pb.field_str([], 1, s.name)
        b2 = Pb.field_u32(b1, 2, s.bpm)
        b3 = Pb.field_packed_u32(b2, 3, s.bass)
        b4 = Pb.field_packed_u32(b3, 4, s.lead)
        b5 = Pb.field_packed_u32(b4, 5, s.pad)
        b6 = Pb.field_packed_u32(b5, 6, s.arp)
        b7 = Pb.field_str(b6, 7, s.style)
        Pb.field_u32(b7, 8, s.hihat_step)
    }

    encode_sfx_step : SfxStep -> List(U8)
    encode_sfx_step = |st| {
        b1 = Pb.field_str([], 1, st.wave)
        b2 = Pb.field_f32(b1, 2, st.freq0)
        b3 = Pb.field_f32(b2, 3, st.freq1)
        b4 = Pb.field_f32(b3, 4, st.dur)
        b5 = Pb.field_f32(b4, 5, st.vol)
        b6 = Pb.field_f32(b5, 6, st.delay)
        b7 = Pb.field_packed_u32(b6, 7, st.notes)
        Pb.field_f32(b7, 8, st.gap)
    }

    encode_sfx : Sfx -> List(U8)
    encode_sfx = |item| {
        var $b = Pb.field_str([], 1, item.name)
        for st in item.steps {
            $b = Pb.field_bytes($b, 2, encode_sfx_step(st))
        }
        $b
    }

    encode_sample : Sample -> List(U8)
    encode_sample = |s| {
        b1 = Pb.field_str([], 1, s.name)
        b2 = Pb.field_str(b1, 2, s.path)
        b3 = Pb.field_f32(b2, 3, s.start_ms)
        b4 = Pb.field_f32(b3, 4, s.end_ms)
        b5 = Pb.field_f32(b4, 5, s.gain)
        b6 = Pb.field_bool(b5, 6, s.exclusive)
        Pb.field_bool(b6, 7, s.loop)
    }

    encode_synth_lab : SynthLab -> List(U8)
    encode_synth_lab = |cfg| {
        b1 = Pb.field_bool([], 1, cfg.enabled)
        b2 = Pb.field_str(b1, 2, cfg.wave1)
        b3 = Pb.field_f32(b2, 3, cfg.freq1)
        b4 = Pb.field_str(b3, 4, cfg.wave2)
        b5 = Pb.field_f32(b4, 5, cfg.freq2)
        b6 = Pb.field_f32(b5, 6, cfg.phase2)
        b7 = Pb.field_str(b6, 7, cfg.op)
        Pb.field_f32(b7, 8, cfg.gain)
    }

    encode_engine_synth : EngineSynth -> List(U8)
    encode_engine_synth = |cfg| {
        b1 = Pb.field_bool([], 1, cfg.enabled)
        b2 = Pb.field_str(b1, 2, cfg.engine)
        b3 = Pb.field_f32(b2, 3, cfg.rpm)
        b4 = Pb.field_f32(b3, 4, cfg.throttle)
        b5 = Pb.field_f32(b4, 5, cfg.boost)
        b6 = Pb.field_f32(b5, 6, cfg.bov)
        b7 = Pb.field_f32(b6, 7, cfg.pop)
        b8 = Pb.field_bool(b7, 8, cfg.limiter)
        b9 = Pb.field_bool(b8, 9, cfg.cranking)
        Pb.field_f32(b9, 10, cfg.gain)
    }

    to_pb : Bank -> List(U8)
    to_pb = |b| {
        var $out = []
        for s in b.songs {
            $out = Pb.field_bytes($out, 1, encode_song(s))
        }
        for fx in b.sfx {
            $out = Pb.field_bytes($out, 2, encode_sfx(fx))
        }
        for smp in b.samples {
            $out = Pb.field_bytes($out, 3, encode_sample(smp))
        }
        $out =
            match b.synth_lab {
                Some(cfg) => Pb.field_msg_present($out, 4, encode_synth_lab(cfg))
                None => $out
            }
        match b.engine_synth {
            Some(cfg) => Pb.field_msg_present($out, 5, encode_engine_synth(cfg))
            None => $out
        }
    }
}
