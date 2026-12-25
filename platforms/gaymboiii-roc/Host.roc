Host := [].{
    draw_rect! : F32, F32, F32, F32, U32 => {}
    draw_circle! : F32, F32, F32, U32, Bool => {}
    draw_line! : F32, F32, F32, F32, F32, U32 => {}
    draw_text! : Str, F32, F32, U32, U32, U32 => {}
    draw_sprite! : Str, F32, F32, U32, Bool, Bool, F32 => {}
    set_alpha! : F32 => {}
    play_sfx! : Str => {}
    set_music! : Str => {}
    register_sprites! : Str => {}
    register_audio! : Str => {}
    save_state! : Str => {}
}
