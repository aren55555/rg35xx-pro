Sprite := [].{
    Swatch : { key : Str, hex : Str }

    SpriteDef : { id : Str, rows : List(Str) }

    Sheet : { palette : List(Swatch), sprites : List(SpriteDef) }

    swatch : Str, Str -> Swatch
    swatch = |key, hex| { key, hex }

    define : Str, List(Str) -> SpriteDef
    define = |id, rows| { id, rows }

    sheet : List(Swatch), List(SpriteDef) -> Sheet
    sheet = |palette, sprites| { palette, sprites }

    empty : Sheet
    empty = { palette: [], sprites: [] }

    join_comma : List(Str), U64, Str -> Str
    join_comma = |items, idx, acc|
        match List.get(items, idx) {
            Ok(item) => {
                next = if idx == 0 { item } else { "${acc},${item}" }
                join_comma(items, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_palette : List(Swatch), U64, Str -> Str
    encode_palette = |swatches, idx, acc|
        match List.get(swatches, idx) {
            Ok(sw) => {
                entry = "\"${sw.key}\":\"${sw.hex}\""
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_palette(swatches, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_rows : List(Str), U64, Str -> Str
    encode_rows = |rows, idx, acc|
        match List.get(rows, idx) {
            Ok(row) => {
                entry = "\"${row}\""
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_rows(rows, idx + 1, next)
            }
            Err(_) => acc
        }

    encode_sprites : List(SpriteDef), U64, Str -> Str
    encode_sprites = |defs, idx, acc|
        match List.get(defs, idx) {
            Ok(def) => {
                rows_json = encode_rows(def.rows, 0, "")
                entry = "{\"id\":\"${def.id}\",\"rows\":[${rows_json}]}"
                next = if idx == 0 { entry } else { "${acc},${entry}" }
                encode_sprites(defs, idx + 1, next)
            }
            Err(_) => acc
        }

    to_json : Sheet -> Str
    to_json = |s| {
        pal = encode_palette(s.palette, 0, "")
        sprs = encode_sprites(s.sprites, 0, "")
        "{\"palette\":{${pal}},\"sprites\":[${sprs}]}"
    }
}
