Save := [].{
    Field : { key : Str, val : Str }

    Data : List(Field)

    none : Str
    none = ""

    str : Str, Str -> Field
    str = |key, val| { key, val }

    i32 : Str, I32 -> Field
    i32 = |key, v| { key, val: v.to_str() }

    i64 : Str, I64 -> Field
    i64 = |key, v| { key, val: v.to_str() }

    u32 : Str, U32 -> Field
    u32 = |key, v| { key, val: v.to_str() }

    f32 : Str, F32 -> Field
    f32 = |key, v| { key, val: v.to_str() }

    f64 : Str, F64 -> Field
    f64 = |key, v| { key, val: v.to_str() }

    bool : Str, Bool -> Field
    bool = |key, v| { key, val: if v { "1" } else { "0" } }

    i32_list : Str, List(I32) -> Field
    i32_list = |key, items| {
        key,
        val: Str.join_with(List.map(items, |v| v.to_str()), ","),
    }

    bool_list : Str, List(Bool) -> Field
    bool_list = |key, items| {
        key,
        val: Str.join_with(List.map(items, |v| if v { "1" } else { "0" }), ""),
    }

    encode : List(Field) -> Str
    encode = |fields|
        Str.join_with(
            List.map(fields, |f| "${f.key}=${f.val}"),
            "\n",
        )

    parse : Str -> Data
    parse = |raw|
        if Str.is_empty(raw) {
            []
        } else {
            var $out = []
            for line in Str.split_on(raw, "\n") {
                if !Str.is_empty(line) {
                    parts = Str.split_on(line, "=")
                    match List.get(parts, 0) {
                        Ok(k) => {
                            var $val_parts = []
                            var $i = 0.U64
                            for p in parts {
                                if $i > 0 {
                                    $val_parts = List.append($val_parts, p)
                                }
                                $i = $i + 1
                            }
                            $out = List.append($out, { key: k, val: Str.join_with($val_parts, "=") })
                        }
                        Err(_) => {}
                    }
                }
            }
            $out
        }

    find_raw : Data, Str -> [Just(Str), Nothing]
    find_raw = |data, key| {
        var $found = Nothing
        for f in data {
            if f.key == key {
                $found = Just(f.val)
            }
        }
        $found
    }

    get_str : Data, Str, Str -> Str
    get_str = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) => v
            Nothing => fallback
        }

    get_i32 : Data, Str, I32 -> I32
    get_i32 = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                match I32.from_str(v) {
                    Ok(n) => n
                    Err(_) => fallback
                }
            Nothing => fallback
        }

    get_i64 : Data, Str, I64 -> I64
    get_i64 = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                match I64.from_str(v) {
                    Ok(n) => n
                    Err(_) => fallback
                }
            Nothing => fallback
        }

    get_u32 : Data, Str, U32 -> U32
    get_u32 = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                match U32.from_str(v) {
                    Ok(n) => n
                    Err(_) => fallback
                }
            Nothing => fallback
        }

    get_f32 : Data, Str, F32 -> F32
    get_f32 = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                match F32.from_str(v) {
                    Ok(n) => n
                    Err(_) => fallback
                }
            Nothing => fallback
        }

    get_f64 : Data, Str, F64 -> F64
    get_f64 = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                match F64.from_str(v) {
                    Ok(n) => n
                    Err(_) => fallback
                }
            Nothing => fallback
        }

    get_bool : Data, Str, Bool -> Bool
    get_bool = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                if v == "1" or v == "true" {
                    True
                } else if v == "0" or v == "false" {
                    False
                } else {
                    fallback
                }
            Nothing => fallback
        }

    get_i32_list : Data, Str, List(I32) -> List(I32)
    get_i32_list = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) =>
                if Str.is_empty(v) {
                    fallback
                } else {
                    parts = Str.split_on(v, ",")
                    var $out = []
                    var $i = 0.U64
                    for fb in fallback {
                        val =
                            match List.get(parts, $i) {
                                Ok(s) =>
                                    match I32.from_str(s) {
                                        Ok(n) => n
                                        Err(_) => fb
                                    }
                                Err(_) => fb
                            }
                        $out = List.append($out, val)
                        $i = $i + 1
                    }
                    $out
                }
            Nothing => fallback
        }

    get_bool_list : Data, Str, List(Bool) -> List(Bool)
    get_bool_list = |data, key, fallback|
        match find_raw(data, key) {
            Just(v) => {
                bytes = Str.to_utf8(v)
                var $out = []
                var $i = 0.U64
                for fb in fallback {
                    val =
                        match List.get(bytes, $i) {
                            Ok(b) => b == 49
                            Err(_) => fb
                        }
                    $out = List.append($out, val)
                    $i = $i + 1
                }
                $out
            }
            Nothing => fallback
        }
}
