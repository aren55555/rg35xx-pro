import Pb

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

    encode_swatch : Swatch -> List(U8)
    encode_swatch = |sw| {
        b0 = Pb.field_str([], 1, sw.key)
        Pb.field_str(b0, 2, sw.hex)
    }

    encode_sprite : SpriteDef -> List(U8)
    encode_sprite = |def| {
        var $b = Pb.field_str([], 1, def.id)
        for row in def.rows {
            $b = Pb.field_str($b, 2, row)
        }
        for sw in def.pal {
            $b = Pb.field_bytes($b, 3, encode_swatch(sw))
        }
        $b
    }

    to_pb : Sheet -> List(U8)
    to_pb = |s|
        if List.is_empty(s.palette) and List.is_empty(s.sprites) {
            []
        } else {
            var $b = []
            for sw in s.palette {
                $b = Pb.field_bytes($b, 1, encode_swatch(sw))
            }
            for sp in s.sprites {
                $b = Pb.field_bytes($b, 2, encode_sprite(sp))
            }
            $b
        }
}
