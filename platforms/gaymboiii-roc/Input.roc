Input := [].{
    Pad : {
        left : Bool,
        right : Bool,
        up : Bool,
        down : Bool,
        start : Bool,
        a : Bool,
        b : Bool,
        x : Bool,
        y : Bool,
        l : Bool,
        r : Bool,
        select : Bool,
        lx : F32,
        ly : F32,
        rx : F32,
        ry : F32,
    }

    has_bit : U32, U32 -> Bool
    has_bit = |mask, bit| (mask // bit) % 2 == 1

    decode_pad : U32, I32, I32, I32, I32 -> Pad
    decode_pad = |mask, lx_i, ly_i, rx_i, ry_i| {
        left: has_bit(mask, 1),
        right: has_bit(mask, 2),
        up: has_bit(mask, 4),
        down: has_bit(mask, 8),
        start: has_bit(mask, 16),
        a: has_bit(mask, 32),
        b: has_bit(mask, 64),
        x: has_bit(mask, 128),
        y: has_bit(mask, 256),
        l: has_bit(mask, 512),
        r: has_bit(mask, 1024),
        select: has_bit(mask, 2048),
        lx: lx_i.to_f32() / 1000.0,
        ly: ly_i.to_f32() / 1000.0,
        rx: rx_i.to_f32() / 1000.0,
        ry: ry_i.to_f32() / 1000.0,
    }
}
