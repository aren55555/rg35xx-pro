Sprite := [].{
    Swatch : { key : Str, hex : Str }

    SpriteDef : { id : Str, rows : List(Str), pal : List(Swatch) }

    Sheet : { palette : List(Swatch), sprites : List(SpriteDef) }

    swatch : Str, Str -> Swatch
    swatch = |key, hex| { key, hex }

    define : Str, List(Str) -> SpriteDef
    define = |id, rows| { id, rows, pal: [] }

    define_with_pal : Str, List(Str), List(Swatch) -> SpriteDef
    define_with_pal = |id, rows, pal| { id, rows, pal }

    sheet : List(Swatch), List(SpriteDef) -> Sheet
    sheet = |palette, sprites| { palette, sprites }

    empty : Sheet
    empty = { palette: [], sprites: [] }

    encode_palette : List(Swatch) -> Str
    encode_palette = |swatches|
        Str.join_with(
            List.map(swatches, |sw| "\"${sw.key}\":\"${sw.hex}\""),
            ",",
        )

    encode_rows : List(Str) -> Str
    encode_rows = |rows|
        Str.join_with(
            List.map(rows, |row| "\"${row}\""),
            ",",
        )

    encode_sprite : SpriteDef -> Str
    encode_sprite = |def| {
        rows_json = encode_rows(def.rows)
        if List.is_empty(def.pal) {
            "{\"id\":\"${def.id}\",\"rows\":[${rows_json}]}"
        } else {
            pal_json = encode_palette(def.pal)
            "{\"id\":\"${def.id}\",\"rows\":[${rows_json}],\"pal\":{${pal_json}}}"
        }
    }

    to_json : Sheet -> Str
    to_json = |s| {
        pal = encode_palette(s.palette)
        sprs = Str.join_with(List.map(s.sprites, encode_sprite), ",")
        "{\"palette\":{${pal}},\"sprites\":[${sprs}]}"
    }
}
