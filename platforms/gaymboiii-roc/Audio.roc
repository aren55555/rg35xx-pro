Audio := [].{
    Song : {
        name : Str,
        bpm : U32,
        bass : List(U32),
        lead : List(U32),
        hihat_step : U32,
    }

    Bank : { songs : List(Song) }

    none : Bank
    none = { songs: [] }

    bank : List(Song) -> Bank
    bank = |songs| { songs: songs }

    song : Str, U32, List(U32), List(U32), U32 -> Song
    song = |name, bpm, bass, lead, hihat_step| { name, bpm, bass, lead, hihat_step }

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

    to_json : Bank -> Str
    to_json = |b|
        if List.len(b.songs) == 0 {
            ""
        } else {
            songs_json = encode_songs(b.songs, 0, "")
            "{\"songs\":{${songs_json}}}"
        }
}
