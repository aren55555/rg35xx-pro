module PlanetView exposing
    ( renderPlanetSidebar
    , renderPlanetViewport
    )

{-| Planet Moon-System View for all 8 planets, including:
  - Clear "NO NATURAL MOONS" indicator for Mercury & Venus
  - Special Earth Presentation: rotating 3D day/night globe lit by the Sun,
    live sunlit-continent indicator, orbiting Moon at true elongation, and
    live illuminated Lunar Phase disk & status!
  - Detailed planet close-ups + real-period orbiting moons for Mars, Jupiter,
    Saturn, Uranus, and Neptune (including retrograde Triton!).
-}

import Astronomy exposing (BodyPos, MoonDef, MoonPhaseInfo, PlanetDef)
import Json.Encode as E


centerX : Float
centerX =
    118.0


centerY : Float
centerY =
    120.0


type alias PaletteColors =
    { panelBg : String
    , panelAlt : String
    , panelBorder : String
    , orbitDim : String
    , orbitHi : String
    , accent : String
    , accentBright : String
    , gold : String
    , green : String
    , textPrimary : String
    , textMuted : String
    }


renderPlanetViewport :
    PaletteColors
    -> Float
    -> Float
    -> Bool
    -> PlanetDef
    -> BodyPos
    -> List E.Value
renderPlanetViewport pal simEpochSec animTime showLabels planet earthPos =
    if planet.id == 2 then
        renderEarthSpecialViewport pal simEpochSec animTime showLabels earthPos

    else
        renderGenericPlanetViewport pal simEpochSec animTime showLabels planet


{-| Special Earth Presentation:
  - Sunlight streaming from the RIGHT (+X) with golden solar rays + "SUN" label
  - Rotating 3D Earth globe (3x3 pixel grid) with real continents, oceans, ice caps,
    day/night terminator, and warm golden city lights on the night hemisphere!
  - Orbiting Moon at true synodic elongation around Earth, lit on its Sun-facing half!
-}
renderEarthSpecialViewport :
    PaletteColors
    -> Float
    -> Float
    -> Bool
    -> BodyPos
    -> List E.Value
renderEarthSpecialViewport pal simEpochSec animTime showLabels earthPos =
    let
        phase =
            Astronomy.computeMoonPhase earthPos simEpochSec

        spinRad =
            Astronomy.earthRotationRad simEpochSec

        orbitR =
            74.0

        -- Moon orbits CCW around Earth; 0 deg = right (+X toward Sun = New Moon), 180 deg = left (Full Moon)
        mx =
            centerX + cos phase.elongationRad * orbitR

        my =
            centerY - sin phase.elongationRad * orbitR

        -- Golden sunlight indicator on right edge of viewport
        sunRays =
            [ drawAlpha 0.25
            , drawLine 244 46 212 46 1 pal.gold
            , drawLine 244 82 216 82 1 pal.gold
            , drawLine 244 120 218 120 1 pal.gold
            , drawLine 244 158 216 158 1 pal.gold
            , drawLine 244 194 212 194 1 pal.gold
            , drawAlpha 1.0
            , drawRect 243 22 3 198 pal.gold
            , drawText "SUN" 236 28 pal.gold 2 1
            , drawText "<<<" 238 38 pal.gold 2 1
            ]

        -- Earth atmospheric halo + rotating day/night 3D globe (R = 27px, 3x3 cells)
        earthHalo =
            [ drawAlpha 0.22
            , drawCircle centerX centerY 31.0 "#3B9EFF" True
            , drawAlpha 1.0
            ]

        earthGlobe =
            renderRotatingEarthGlobe centerX centerY 27.0 spinRad

        -- Moon orbit ring + Moon itself (lit on +X Sun-facing side, dark on -X shadow side!)
        moonOrbit =
            [ drawCircle centerX centerY orbitR pal.orbitHi False ]

        moonDisk =
            renderOrbitingMoon mx my 7.0

        moonLabel =
            if showLabels then
                let
                    ly =
                        if my > 200 then
                            my - 15

                        else
                            my + 10
                in
                [ drawText "MOON" mx ly pal.gold 1 1 ]

            else
                []

        -- Subtle Day / Night tags below globe
        dayNightTags =
            [ drawText "NIGHT" (centerX - 24) (centerY + 34) "#6D85B8" 1 1
            , drawText "DAY" (centerX + 22) (centerY + 34) pal.gold 1 1
            ]

        _ =
            animTime
    in
    sunRays
        ++ moonOrbit
        ++ earthHalo
        ++ earthGlobe
        ++ dayNightTags
        ++ moonDisk
        ++ moonLabel
        ++ [ drawText "EARTH & MOON (LIVE)" 8 24 pal.accentBright 0 1 ]


{-| Render a rotating 3D Earth sphere using 3x3 pixel cells with real world map,
polar ice caps, day/night terminator lit from +X (right), and golden night city lights!
-}
renderRotatingEarthGlobe : Float -> Float -> Float -> Float -> List E.Value
renderRotatingEarthGlobe cx cy radius spinRad =
    let
        step =
            3

        halfSteps =
            round (radius / toFloat step)

        rSq =
            radius * radius

        coords =
            List.range -halfSteps halfSteps
                |> List.concatMap
                    (\gy ->
                        List.range -halfSteps halfSteps
                            |> List.map (\gx -> ( gx, gy ))
                    )

        drawCell ( gx, gy ) =
            let
                dx =
                    toFloat (gx * step)

                dy =
                    toFloat (gy * step)

                d2 =
                    dx * dx + dy * dy
            in
            if d2 > rSq then
                Nothing

            else
                let
                    nx =
                        dx / radius

                    ny =
                        dy / radius

                    nz =
                        sqrt (max 0.0 (1.0 - nx * nx - ny * ny))

                    -- Spherical longitude & latitude on rotating Earth:
                    -- Front face is facing viewer; Earth spins eastward (left -> right across front)
                    -- so increasing spinRad shifts geographic longitudes rightward!
                    lonRad =
                        atan2 nx nz - spinRad

                    lonNorm =
                        lonRad / (2.0 * pi) - toFloat (floor (lonRad / (2.0 * pi)))

                    lonBin =
                        modBy 24 (floor (lonNorm * 24.0))

                    latNorm =
                        clamp 0.0 0.999 ((ny + 1.0) * 0.5)

                    latBin =
                        clamp 0 11 (floor (latNorm * 12.0))

                    isPolar =
                        abs ny > 0.82

                    land =
                        isEarthLand lonBin latBin

                    city =
                        isEarthCity lonBin latBin

                    -- Sun comes from the RIGHT (+X) with slight front angle so day/night split is crisp
                    sunDot =
                        nx * 0.96 + nz * 0.28

                    col =
                        if isPolar then
                            if sunDot > 0.08 then
                                "#F2F8FF"

                            else if sunDot > -0.14 then
                                "#8BA6C9"

                            else
                                "#263654"

                        else if sunDot > 0.12 then
                            -- Bright Daytime!
                            if land then
                                if abs ny < 0.25 && lonBin >= 11 && lonBin <= 15 then
                                    "#D9B96A" -- Sahara / Arabian desert!

                                else if sunDot > 0.55 then
                                    "#3EE67C"

                                else
                                    "#24B55B"

                            else if sunDot > 0.58 then
                                "#2C8EFF"

                            else
                                "#1A67CC"

                        else if sunDot > -0.12 then
                            -- Warm Sunset / Sunrise Terminator Band!
                            if land then
                                "#7A5B3A"

                            else
                                "#2B3C6B"

                        else if land then
                            -- Nighttime Land + Golden City Lights!
                            if city then
                                "#FFD147"

                            else
                                "#132238"

                        else
                            -- Nighttime Deep Ocean
                            "#071229"
                in
                Just (drawRect (cx + dx - 1) (cy + dy - 1) (toFloat step) (toFloat step) col)
    in
    List.filterMap drawCell coords


{-| 24x12 equirectangular Earth continent bitmap (col 0 = -180 deg Pacific, col 12 = 0 deg Prime Meridian).
-}
isEarthLand : Int -> Int -> Bool
isEarthLand col row =
    case row of
        0 ->
            col >= 7 && col <= 11

        1 ->
            (col >= 2 && col <= 9) || (col >= 12 && col <= 21)

        2 ->
            (col >= 3 && col <= 8) || (col >= 11 && col <= 22)

        3 ->
            (col >= 4 && col <= 8) || (col >= 11 && col <= 21)

        4 ->
            (col >= 4 && col <= 7) || (col >= 11 && col <= 20)

        5 ->
            (col >= 5 && col <= 6) || (col >= 11 && col <= 19)

        6 ->
            (col >= 6 && col <= 9) || (col >= 12 && col <= 16) || (col >= 18 && col <= 20)

        7 ->
            (col >= 7 && col <= 9) || (col >= 13 && col <= 15) || (col >= 19 && col <= 21)

        8 ->
            (col >= 7 && col <= 9) || (col >= 13 && col <= 15) || (col >= 19 && col <= 22)

        9 ->
            (col >= 7 && col <= 8) || (col >= 13 && col <= 14) || (col >= 20 && col <= 21)

        10 ->
            col == 7

        _ ->
            True


isEarthCity : Int -> Int -> Bool
isEarthCity col row =
    (row == 3 && (col == 5 || col == 7 || col == 12 || col == 13 || col == 19 || col == 21))
        || (row == 4 && (col == 6 || col == 12 || col == 17 || col == 20))
        || (row == 7 && (col == 8 || col == 14 || col == 21))


{-| Orbiting Moon rendered with a crisp 50/50 vertical terminator:
Sun-facing right half (+X) bright silver, left shadow half (-X) dark slate.
-}
renderOrbitingMoon : Float -> Float -> Float -> List E.Value
renderOrbitingMoon mx my r =
    let
        step =
            2

        halfSteps =
            round (r / toFloat step)

        rSq =
            r * r

        coords =
            List.range -halfSteps halfSteps
                |> List.concatMap
                    (\gy ->
                        List.range -halfSteps halfSteps
                            |> List.map (\gx -> ( gx, gy ))
                    )

        drawCell ( gx, gy ) =
            let
                dx =
                    toFloat (gx * step)

                dy =
                    toFloat (gy * step)
            in
            if dx * dx + dy * dy > rSq then
                Nothing

            else
                let
                    col =
                        if dx > 0 then
                            "#F2F6FF"

                        else if dx == 0 then
                            "#B4C0D8"

                        else
                            "#23293A"
                in
                Just (drawRect (mx + dx - 1) (my + dy - 1) (toFloat step) (toFloat step) col)
    in
    List.filterMap drawCell coords
        ++ [ drawCircle mx my (r + 0.5) "#7B87A3" False ]


{-| Render the Moon's exact visible phase as seen from Earth (for the right sidebar card!).
  - elongationDeg = 0   -> NEW MOON (all dark)
  - elongationDeg = 90  -> FIRST QUARTER (right half bright)
  - elongationDeg = 180 -> FULL MOON (all bright)
  - elongationDeg = 270 -> LAST QUARTER (left half bright)
-}
renderLunarPhaseDisc : Float -> Float -> Float -> MoonPhaseInfo -> List E.Value
renderLunarPhaseDisc cx cy radius phase =
    let
        step =
            2

        halfSteps =
            round (radius / toFloat step)

        rSq =
            radius * radius

        -- Sun direction vector relative to Earth-Moon line-of-sight:
        -- At elongation=0 (New): sun is behind Moon (-Z), so visible face is dark.
        -- At elongation=180 (Full): sun is behind Earth (+Z), so visible face is fully lit.
        -- Waxing (0..180): right limb (+X) lit first; Waning (180..360): left limb (-X) stays lit!
        sx =
            sin phase.elongationRad

        sz =
            -(cos phase.elongationRad)

        coords =
            List.range -halfSteps halfSteps
                |> List.concatMap
                    (\gy ->
                        List.range -halfSteps halfSteps
                            |> List.map (\gx -> ( gx, gy ))
                    )

        drawCell ( gx, gy ) =
            let
                dx =
                    toFloat (gx * step)

                dy =
                    toFloat (gy * step)

                d2 =
                    dx * dx + dy * dy
            in
            if d2 > rSq then
                Nothing

            else
                let
                    nx =
                        dx / radius

                    ny =
                        dy / radius

                    nz =
                        sqrt (max 0.0 (1.0 - nx * nx - ny * ny))

                    lit =
                        nx * sx + nz * sz

                    -- Subtle lunar maria texture
                    maria =
                        ((gx + gy * 2) |> modBy 5) == 0 && dx < 3 && dy < 2

                    col =
                        if lit > 0.14 then
                            if maria then
                                "#BDC8DC"

                            else
                                "#F4F7FF"

                        else if lit > -0.08 then
                            "#7E8BA3"

                        else
                            "#181D2B"
                in
                Just (drawRect (cx + dx - 1) (cy + dy - 1) (toFloat step) (toFloat step) col)
    in
    List.filterMap drawCell coords
        ++ [ drawCircle cx cy (radius + 0.5) "#596480" False ]


{-| Render Moon System View for Mercury, Venus, Mars, Jupiter, Saturn, Uranus, or Neptune.
-}
renderGenericPlanetViewport :
    PaletteColors
    -> Float
    -> Float
    -> Bool
    -> PlanetDef
    -> List E.Value
renderGenericPlanetViewport pal simEpochSec animTime showLabels planet =
    let
        maxOrbitR =
            88.0

        planetR =
            if List.isEmpty planet.moons then
                28.0

            else if planet.id == 4 || planet.id == 5 then
                20.0

            else
                18.0

        -- Large detailed close-up planet disk with day/night shading
        planetBody =
            renderCloseUpPlanet planet centerX centerY planetR

        headerTag =
            if planet.totalMoons == 0 then
                planet.name ++ " (0 MOONS)"

            else if List.length planet.moons < planet.totalMoons then
                planet.name ++ " (" ++ String.fromInt planet.totalMoons ++ " MOONS)"

            else
                planet.name ++ " (" ++ String.fromInt planet.totalMoons ++ " MOONS)"

        moonOrbitsAndBodies =
            if List.isEmpty planet.moons then
                -- Clear, unmistakable indicator that Mercury / Venus has NO MOONS!
                [ drawRect 34 160 172 30 pal.panelAlt
                , drawRect 34 160 172 1 pal.gold
                , drawRect 34 189 172 1 pal.gold
                , drawText "NO NATURAL MOONS" 120 167 pal.gold 1 1
                , drawText "0 MOONS IN ORBIT" 120 178 pal.textMuted 1 1
                ]

            else
                planet.moons
                    |> List.concatMap
                        (\m ->
                            let
                                rOrb =
                                    m.orbitFrac * maxOrbitR

                                ang =
                                    Astronomy.moonAngleRad m simEpochSec

                                mx =
                                    centerX + cos ang * rOrb

                                my =
                                    centerY - sin ang * rOrb

                                lbl =
                                    if showLabels then
                                        let
                                            ly =
                                                if my > 202 then
                                                    my - m.radiusPx - 8

                                                else
                                                    my + m.radiusPx + 3
                                        in
                                        [ drawText m.shortName mx ly pal.textPrimary 1 1 ]

                                    else
                                        []
                            in
                            [ drawCircle centerX centerY rOrb pal.orbitDim False
                            , drawCircle mx my m.radiusPx m.color True
                            ]
                                ++ lbl
                        )

        _ =
            animTime
    in
    moonOrbitsAndBodies
        ++ planetBody
        ++ [ drawText headerTag 8 24 pal.accentBright 0 1 ]


renderCloseUpPlanet : PlanetDef -> Float -> Float -> Float -> List E.Value
renderCloseUpPlanet planet cx cy r =
    let
        backRings =
            if planet.id == 5 then
                -- Saturn iconic multi-band tilted icy rings!
                [ drawLine (cx - r - 17) (cy + 7) (cx + r + 17) (cy - 7) 4 "#E8D38A"
                , drawLine (cx - r - 14) (cy + 6) (cx + r + 14) (cy - 6) 2 "#9C844B"
                , drawLine (cx - r - 11) (cy + 5) (cx + r + 11) (cy - 5) 2 "#FFF5CC"
                ]

            else if planet.id == 6 then
                -- Uranus subtle near-vertical icy ring (98 deg axial tilt!)
                [ drawLine (cx - 4) (cy - r - 11) (cx + 4) (cy + r + 11) 1 "#8BE7F0" ]

            else
                []

        surfaceDetails =
            case planet.id of
                0 ->
                    -- Mercury craters
                    [ drawCircle (cx - 7) (cy - 5) 4.0 "#8E877E" True
                    , drawCircle (cx + 8) (cy + 6) 5.0 "#9C958B" True
                    , drawCircle (cx + 4) (cy - 9) 3.0 "#8E877E" True
                    ]

                1 ->
                    -- Venus swirling golden clouds
                    [ drawLine (cx - 18) (cy - 7) (cx + 18) (cy - 4) 3 "#FFE59E"
                    , drawLine (cx - 20) (cy + 4) (cx + 18) (cy + 7) 3 "#D9A85B"
                    ]

                3 ->
                    -- Mars north polar ice cap + dark maria
                    [ drawCircle cx (cy - r + 4) 4.0 "#F2F6FF" True
                    , drawCircle (cx + 5) (cy + 3) 4.5 "#B53E26" True
                    ]

                4 ->
                    -- Jupiter cloud bands + Great Red Spot!
                    [ drawLine (cx - r + 3) (cy - 7) (cx + r - 3) (cy - 7) 3 "#C77E48"
                    , drawLine (cx - r + 2) (cy + 1) (cx + r - 2) (cy + 1) 2 "#FFF0D1"
                    , drawLine (cx - r + 4) (cy + 7) (cx + r - 4) (cy + 7) 3 "#B86E3D"
                    , drawCircle (cx + 6) (cy + 5) 3.5 "#E04A2B" True
                    ]

                7 ->
                    -- Neptune cobalt bands + Great Dark Spot
                    [ drawLine (cx - r + 3) (cy - 5) (cx + r - 3) (cy - 5) 2 "#6E9BFF"
                    , drawCircle (cx + 5) (cy + 4) 3.5 "#2648B8" True
                    ]

                _ ->
                    []
    in
    backRings
        ++ [ drawCircle cx cy r planet.color True
           , drawCircle (cx + r * 0.25) (cy - r * 0.18) (r * 0.62) planet.rimColor True
           , drawCircle (cx + r * 0.1) (cy - r * 0.05) (r * 0.85) planet.color True
           ]
        ++ surfaceDetails
        ++ [ drawCircle cx cy r planet.rimColor False ]


{-| Right-hand sidebar telemetry for Planet Moon View (Special Earth Lunar Status vs Planet Moons list).
-}
renderPlanetSidebar :
    PaletteColors
    -> Float
    -> Float
    -> PlanetDef
    -> BodyPos
    -> List E.Value
renderPlanetSidebar pal simEpochSec sx planet earthPos =
    let
        sw =
            132.0
    in
    if planet.id == 2 then
        let
            phase =
                Astronomy.computeMoonPhase earthPos simEpochSec

            civil =
                Astronomy.civilFromEpochSec simEpochSec

            dayRegion =
                if civil.hour >= 15 && civil.hour < 22 then
                    "DAY: AMERICAS"

                else if civil.hour >= 9 && civil.hour < 15 then
                    "DAY: EUR / AFR"

                else if civil.hour >= 3 && civil.hour < 9 then
                    "DAY: ASIA / AUS"

                else
                    "DAY: PACIFIC"
        in
        [ drawRect (sx + 4) 100 (sw - 6) 118 pal.panelAlt
        , drawRect (sx + 4) 100 (sw - 6) 1 pal.gold
        , drawRect (sx + 4) 217 (sw - 6) 1 pal.panelBorder
        , drawText "MOON STATUS" (sx + sw / 2) 104 pal.accentBright 1 1
        ]
            ++ renderLunarPhaseDisc (sx + 25) 131 12.0 phase
            ++ [ drawText (String.fromInt phase.illumPct ++ "% LIT") (sx + 46) 121 pal.gold 0 1
               , drawText ("DAY " ++ Astronomy.formatFixed1 phase.ageDays) (sx + 46) 133 pal.textPrimary 0 1
               , drawText phase.status (sx + sw / 2) 152 pal.gold 1 1
               , drawRect (sx + 10) 164 (sw - 18) 1 pal.panelBorder
               , drawText dayRegion (sx + sw / 2) 170 pal.green 1 1
               , drawText "1 MOON (LUNA)" (sx + sw / 2) 183 pal.textMuted 1 1
               ]

    else
        let
            moonSummary =
                if planet.totalMoons == 0 then
                    "0 MOONS"

                else if List.length planet.moons < planet.totalMoons then
                    String.fromInt planet.totalMoons ++ " MOONS (" ++ String.fromInt (List.length planet.moons) ++ " SHOWN)"

                else
                    String.fromInt planet.totalMoons ++ " MOONS"

            moonRows =
                if List.isEmpty planet.moons then
                    [ drawText "NO NATURAL MOONS" (sx + sw / 2) 144 pal.gold 1 1
                    , drawText "SOLO ORBIT AROUND" (sx + sw / 2) 160 pal.textMuted 1 1
                    , drawText "THE SUN!" (sx + sw / 2) 172 pal.textMuted 1 1
                    ]

                else
                    planet.moons
                        |> List.take 6
                        |> List.indexedMap
                            (\i m ->
                                let
                                    ry =
                                        133.0 + toFloat i * 11.0

                                    pAbs =
                                        abs m.periodDays

                                    pStr =
                                        if pAbs < 1.0 then
                                            Astronomy.formatFixed1 (pAbs * 24.0) ++ "H"

                                        else
                                            Astronomy.formatFixed1 pAbs ++ "D"

                                    dirTag =
                                        if m.periodDays < 0 then
                                            "*"

                                        else
                                            ""
                                in
                                [ drawCircle (sx + 13) (ry + 3) 2.5 m.color True
                                , drawText (m.name ++ dirTag) (sx + 20) ry pal.textPrimary 0 1
                                , drawText pStr (sx + sw - 7) ry pal.textMuted 2 1
                                ]
                            )
                        |> List.concat
        in
        [ drawRect (sx + 4) 100 (sw - 6) 118 pal.panelAlt
        , drawRect (sx + 4) 100 (sw - 6) 1 pal.gold
        , drawRect (sx + 4) 217 (sw - 6) 1 pal.panelBorder
        , drawCircle (sx + 18) 113 (min 6 (planet.radiusPx + 1)) planet.color True
        , drawText planet.name (sx + 30) 110 pal.gold 0 1
        , drawText moonSummary (sx + sw / 2) 123 pal.accentBright 1 1
        ]
            ++ moonRows



-- DRAW PRIMITIVE ENCODERS


drawRect : Float -> Float -> Float -> Float -> String -> E.Value
drawRect x y w h col =
    E.list identity [ E.string "r", E.float x, E.float y, E.float w, E.float h, E.string col ]


drawText : String -> Float -> Float -> String -> Int -> Float -> E.Value
drawText str x y col align scale =
    E.list identity
        [ E.string "t"
        , E.string str
        , E.float x
        , E.float y
        , E.string col
        , E.int align
        , E.float scale
        ]


drawCircle : Float -> Float -> Float -> String -> Bool -> E.Value
drawCircle x y r col filled =
    E.list identity
        [ E.string "c"
        , E.float x
        , E.float y
        , E.float r
        , E.string col
        , E.bool filled
        ]


drawLine : Float -> Float -> Float -> Float -> Float -> String -> E.Value
drawLine x1 y1 x2 y2 thickness col =
    E.list identity
        [ E.string "l"
        , E.float x1
        , E.float y1
        , E.float x2
        , E.float y2
        , E.float thickness
        , E.string col
        ]


drawAlpha : Float -> E.Value
drawAlpha a =
    E.list identity [ E.string "a", E.float a ]
