Pb := [].{
    # Pure-Roc Protobuf3 wire format encoder (List(U8), zero external deps).
    # Wire types: 0 = varint, 2 = length-delimited, 5 = 32-bit IEEE-754 float.

    append_varint : List(U8), U64 -> List(U8)
    append_varint = |buf, raw| {
        var $out = buf
        var $v = raw
        if $v < 128 {
            List.append($out, $v.to_u8_wrap())
        } else {
            # Max 10 bytes for U64 varint (unrolled loop avoids recursion depth)
            var $done = False
            for _ in [0.U8, 1, 2, 3, 4, 5, 6, 7, 8, 9] {
                if !$done {
                    low = ($v % 128).to_u8_wrap()
                    $v = $v // 128
                    if $v == 0 {
                        $out = List.append($out, low)
                        $done = True
                    } else {
                        $out = List.append($out, low + 128)
                    }
                }
            }
            $out
        }
    }

    append_tag : List(U8), U64, U64 -> List(U8)
    append_tag = |buf, field_num, wire_type|
        append_varint(buf, field_num * 8 + wire_type)

    field_u32 : List(U8), U64, U32 -> List(U8)
    field_u32 = |buf, field_num, val|
        if val == 0 {
            buf
        } else {
            append_varint(append_tag(buf, field_num, 0), val.to_u64())
        }

    field_bool : List(U8), U64, Bool -> List(U8)
    field_bool = |buf, field_num, val|
        if val {
            List.append(append_tag(buf, field_num, 0), 1.U8)
        } else {
            buf
        }

    field_bytes : List(U8), U64, List(U8) -> List(U8)
    field_bytes = |buf, field_num, payload|
        if List.is_empty(payload) {
            buf
        } else {
            b1 = append_tag(buf, field_num, 2)
            b2 = append_varint(b1, List.len(payload))
            List.concat(b2, payload)
        }

    # Always emits a length-delimited submessage field even when its body is empty
    # (preserves proto3 presence for optional submessages like SynthLabSpec / EngineSynthSpec).
    field_msg_present : List(U8), U64, List(U8) -> List(U8)
    field_msg_present = |buf, field_num, payload| {
        b1 = append_tag(buf, field_num, 2)
        b2 = append_varint(b1, List.len(payload))
        List.concat(b2, payload)
    }

    field_str : List(U8), U64, Str -> List(U8)
    field_str = |buf, field_num, s|
        if Str.is_empty(s) {
            buf
        } else {
            field_bytes(buf, field_num, Str.to_utf8(s))
        }

    field_packed_u32 : List(U8), U64, List(U32) -> List(U8)
    field_packed_u32 = |buf, field_num, vals|
        if List.is_empty(vals) {
            buf
        } else {
            var $packed = []
            for v in vals {
                $packed = append_varint($packed, v.to_u64())
            }
            field_bytes(buf, field_num, $packed)
        }

    # Pure-Roc IEEE-754 binary32 bit packer (exact for 0.0 and normal floats).
    f32_to_ieee_u32 : F32 -> U32
    f32_to_ieee_u32 = |x|
        if x == 0.0 {
            0.U32
        } else {
            neg = x < 0.0
            var $v = if neg { -x } else { x }
            var $exp = 127.I32

            # Fast binary normalization into [1.0, 2.0)
            if $v >= 65536.0 {
                $v = $v / 65536.0
                $exp = $exp + 16
            }
            if $v >= 256.0 {
                $v = $v / 256.0
                $exp = $exp + 8
            }
            if $v >= 16.0 {
                $v = $v / 16.0
                $exp = $exp + 4
            }
            for _ in [0.U8, 1, 2, 3, 4, 5, 6, 7] {
                if $v >= 2.0 and $exp < 254 {
                    $v = $v * 0.5
                    $exp = $exp + 1
                }
            }
            if $v < 0.000015258789 {
                $v = $v * 65536.0
                $exp = $exp - 16
            }
            if $v < 0.00390625 {
                $v = $v * 256.0
                $exp = $exp - 8
            }
            if $v < 0.0625 {
                $v = $v * 16.0
                $exp = $exp - 4
            }
            for _ in [0.U8, 1, 2, 3, 4, 5, 6, 7] {
                if $v < 1.0 and $exp > 1 {
                    $v = $v * 2.0
                    $exp = $exp - 1
                }
            }

            if $exp <= 0 or $v < 0.5 {
                0.U32
            } else if $exp >= 255 {
                (if neg { 2147483648.U32 } else { 0.U32 }) + 2139095040.U32
            } else {
                scaled = ($v - 1.0) * 8388608.0 + 0.5
                raw_mant =
                    match scaled.to_u32_try() {
                        Ok(m) => m
                        Err(_) => 0.U32
                    }
                var $mant = raw_mant
                var $final_exp = $exp
                if $mant >= 8388608 {
                    $mant = 0
                    $final_exp = $final_exp + 1
                }
                exp_u =
                    match $final_exp.to_u32_try() {
                        Ok(e) => e
                        Err(_) => 0.U32
                    }
                sign_bits = if neg { 2147483648.U32 } else { 0.U32 }
                sign_bits + exp_u * 8388608 + $mant
            }
        }

    field_f32 : List(U8), U64, F32 -> List(U8)
    field_f32 = |buf, field_num, val|
        if val == 0.0 {
            buf
        } else {
            bits = f32_to_ieee_u32(val)
            b0 = (bits % 256).to_u8_wrap()
            b1 = ((bits // 256) % 256).to_u8_wrap()
            b2 = ((bits // 65536) % 256).to_u8_wrap()
            b3 = ((bits // 16777216) % 256).to_u8_wrap()
            a0 = append_tag(buf, field_num, 5)
            a1 = List.append(a0, b0)
            a2 = List.append(a1, b1)
            a3 = List.append(a2, b2)
            List.append(a3, b3)
        }
}
