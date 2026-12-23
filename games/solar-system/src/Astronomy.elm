module Astronomy exposing
    ( BodyPos
    , CivilDateTime
    , PlanetDef
    , civilFromEpochSec
    , computeMoonLonRad
    , computePlanetPos
    , formatDate
    , formatDelta
    , formatFixed1
    , formatFixed2
    , formatTimeUtc
    , orbitSampleAU
    , planets
    )

{-| NASA JPL J2000.0 Mean Keplerian Orbital Elements for all 8 planets + Earth's Moon,
Newton-Raphson Kepler solver, and exact Gregorian civil date/time math from Unix epoch.
-}


type alias PlanetDef =
    { id : Int
    , name : String
    , shortName : String
    , a : Float -- Semi-major axis (AU)
    , e : Float -- Orbital eccentricity
    , l0Deg : Float -- Mean longitude at J2000.0 (deg)
    , nDegPerDay : Float -- Mean motion (deg/day)
    , wBarDeg : Float -- Longitude of perihelion (deg)
    , periodLabel : String
    , color : String
    , rimColor : String
    , radiusPx : Float
    , hasRings : Bool
    , isInner : Bool
    , fact : String
    }


type alias BodyPos =
    { xAU : Float
    , yAU : Float
    , rAU : Float
    , lonDeg : Float
    }


type alias CivilDateTime =
    { year : Int
    , month : Int
    , day : Int
    , hour : Int
    , minute : Int
    }


{-| All 8 planets in order from the Sun (NASA JPL J2000.0 elements).
-}
planets : List PlanetDef
planets =
    [ { id = 0
      , name = "MERCURY"
      , shortName = "MER"
      , a = 0.387099
      , e = 0.205636
      , l0Deg = 252.2509
      , nDegPerDay = 4.09233445
      , wBarDeg = 77.4578
      , periodLabel = "88.0 DAYS"
      , color = "#B9B2A8"
      , rimColor = "#E6E0D8"
      , radiusPx = 2.5
      , hasRings = False
      , isInner = True
      , fact = "FASTEST: 47 KM/SEC"
      }
    , { id = 1
      , name = "VENUS"
      , shortName = "VEN"
      , a = 0.723336
      , e = 0.006777
      , l0Deg = 181.9798
      , nDegPerDay = 1.60213034
      , wBarDeg = 131.6025
      , periodLabel = "224.7 DAYS"
      , color = "#F2C97D"
      , rimColor = "#FFF0C2"
      , radiusPx = 3.5
      , hasRings = False
      , isInner = True
      , fact = "SPINS BACKWARDS!"
      }
    , { id = 2
      , name = "EARTH"
      , shortName = "EAR"
      , a = 1.000003
      , e = 0.016711
      , l0Deg = 100.4646
      , nDegPerDay = 0.98560911
      , wBarDeg = 102.9377
      , periodLabel = "365.25 DAYS"
      , color = "#3B9EFF"
      , rimColor = "#54EA74"
      , radiusPx = 4.0
      , hasRings = False
      , isInner = True
      , fact = "YOU ARE HERE!"
      }
    , { id = 3
      , name = "MARS"
      , shortName = "MAR"
      , a = 1.52371
      , e = 0.093394
      , l0Deg = 355.4533
      , nDegPerDay = 0.52403295
      , wBarDeg = 336.0408
      , periodLabel = "687.0 DAYS"
      , color = "#E85D3F"
      , rimColor = "#FF997A"
      , radiusPx = 3.2
      , hasRings = False
      , isInner = True
      , fact = "TALLEST VOLCANO!"
      }
    , { id = 4
      , name = "JUPITER"
      , shortName = "JUP"
      , a = 5.202887
      , e = 0.048386
      , l0Deg = 34.3964
      , nDegPerDay = 0.08309121
      , wBarDeg = 14.7285
      , periodLabel = "11.86 YRS"
      , color = "#E3A76F"
      , rimColor = "#FFF2D6"
      , radiusPx = 6.5
      , hasRings = False
      , isInner = False
      , fact = "GIANT WITH 95 MOONS"
      }
    , { id = 5
      , name = "SATURN"
      , shortName = "SAT"
      , a = 9.536676
      , e = 0.053862
      , l0Deg = 49.9542
      , nDegPerDay = 0.03345965
      , wBarDeg = 92.5989
      , periodLabel = "29.46 YRS"
      , color = "#E8D38A"
      , rimColor = "#FFF7CC"
      , radiusPx = 5.5
      , hasRings = True
      , isInner = False
      , fact = "ICY RINGS 282K KM"
      }
    , { id = 6
      , name = "URANUS"
      , shortName = "URA"
      , a = 19.189165
      , e = 0.047257
      , l0Deg = 313.2381
      , nDegPerDay = 0.01173129
      , wBarDeg = 170.9543
      , periodLabel = "84.01 YRS"
      , color = "#6CE5F0"
      , rimColor = "#BDF9FF"
      , radiusPx = 4.5
      , hasRings = False
      , isInner = False
      , fact = "TILTS 98 DEG SIDE!"
      }
    , { id = 7
      , name = "NEPTUNE"
      , shortName = "NEP"
      , a = 30.069923
      , e = 0.00859
      , l0Deg = 304.8799
      , nDegPerDay = 0.00598106
      , wBarDeg = 44.9648
      , periodLabel = "164.8 YRS"
      , color = "#4A7BFF"
      , rimColor = "#9BB8FF"
      , radiusPx = 4.5
      , hasRings = False
      , isInner = False
      , fact = "WINDS 2,100 KM/H!"
      }
    ]


{-| Days since J2000.0 (2000-01-01 12:00:00 UTC, Unix epoch 946728000).
-}
daysSinceJ2000 : Float -> Float
daysSinceJ2000 epochSec =
    (epochSec - 946728000.0) / 86400.0


normDeg : Float -> Float
normDeg d =
    let
        r =
            d - 360.0 * toFloat (floor (d / 360.0))
    in
    if r < 0 then
        r + 360.0

    else
        r


degToRad : Float -> Float
degToRad d =
    d * pi / 180.0


radToDeg : Float -> Float
radToDeg r =
    r * 180.0 / pi


{-| Solve Kepler's equation E - e*sin(E) = M via 5 Newton-Raphson iterations.
-}
solveKepler : Float -> Float -> Float
solveKepler mRad ecc =
    let
        step eVal =
            eVal - (eVal - ecc * sin eVal - mRad) / (1.0 - ecc * cos eVal)
    in
    mRad
        |> step
        |> step
        |> step
        |> step
        |> step


{-| Compute real heliocentric ecliptic position (AU & longitude) for a planet at epochSec.
-}
computePlanetPos : PlanetDef -> Float -> BodyPos
computePlanetPos p epochSec =
    let
        d =
            daysSinceJ2000 epochSec

        meanLon =
            normDeg (p.l0Deg + p.nDegPerDay * d)

        meanAnomRad =
            degToRad (normDeg (meanLon - p.wBarDeg))

        eccAnom =
            solveKepler meanAnomRad p.e

        cosE =
            cos eccAnom

        sinE =
            sin eccAnom

        rAU =
            p.a * (1.0 - p.e * cosE)

        trueAnom =
            atan2 (sqrt (1.0 - p.e * p.e) * sinE) (cosE - p.e)

        lonRad =
            trueAnom + degToRad p.wBarDeg

        lonDeg =
            normDeg (radToDeg lonRad)
    in
    { xAU = rAU * cos lonRad
    , yAU = rAU * sin lonRad
    , rAU = rAU
    , lonDeg = lonDeg
    }


{-| Sample one point along a planet's true Keplerian ellipse for orbit ring rendering.
-}
orbitSampleAU : PlanetDef -> Float -> ( Float, Float )
orbitSampleAU p eccAnom =
    let
        cosE =
            cos eccAnom

        sinE =
            sin eccAnom

        rAU =
            p.a * (1.0 - p.e * cosE)

        trueAnom =
            atan2 (sqrt (1.0 - p.e * p.e) * sinE) (cosE - p.e)

        lonRad =
            trueAnom + degToRad p.wBarDeg
    in
    ( rAU * cos lonRad, rAU * sin lonRad )


{-| Geocentric ecliptic longitude of Earth's Moon (radians) at epochSec.
-}
computeMoonLonRad : Float -> Float
computeMoonLonRad epochSec =
    let
        d =
            daysSinceJ2000 epochSec

        lDeg =
            normDeg (218.316 + 13.176396 * d)
    in
    degToRad lDeg



-- EXACT GREGORIAN CALENDAR CONVERSION (Howard Hinnant's civil-from-days algorithm)


floorDiv : Int -> Int -> Int
floorDiv a b =
    let
        q =
            a // b

        r =
            remainderBy b a
    in
    if r /= 0 && ((r < 0) /= (b < 0)) then
        q - 1

    else
        q


civilFromEpochSec : Float -> CivilDateTime
civilFromEpochSec epochSec =
    let
        totalDays =
            floor (epochSec / 86400.0)

        secOfDay =
            floor (epochSec - toFloat totalDays * 86400.0)

        clampedSec =
            clamp 0 86399 secOfDay

        hour =
            clampedSec // 3600

        minute =
            modBy 60 (clampedSec // 60)

        -- Shift epoch from 1970-01-01 to 0000-03-01
        z =
            totalDays + 719468

        era =
            floorDiv z 146097

        doe =
            z - era * 146097

        yoe =
            (doe - doe // 1460 + doe // 36524 - doe // 146096) // 365

        y0 =
            yoe + era * 400

        doy =
            doe - (365 * yoe + yoe // 4 - yoe // 100)

        mp =
            (5 * doy + 2) // 153

        day =
            doy - (153 * mp + 2) // 5 + 1

        month =
            if mp < 10 then
                mp + 3

            else
                mp - 9

        year =
            if month <= 2 then
                y0 + 1

            else
                y0
    in
    { year = year
    , month = month
    , day = day
    , hour = hour
    , minute = minute
    }


pad2 : Int -> String
pad2 n =
    if n < 10 then
        "0" ++ String.fromInt n

    else
        String.fromInt n


pad4 : Int -> String
pad4 n =
    if n < 0 then
        "-" ++ pad4 (negate n)

    else if n < 10 then
        "000" ++ String.fromInt n

    else if n < 100 then
        "00" ++ String.fromInt n

    else if n < 1000 then
        "0" ++ String.fromInt n

    else
        String.fromInt n


formatDate : CivilDateTime -> String
formatDate dt =
    pad4 dt.year ++ "-" ++ pad2 dt.month ++ "-" ++ pad2 dt.day


formatTimeUtc : CivilDateTime -> String
formatTimeUtc dt =
    pad2 dt.hour ++ ":" ++ pad2 dt.minute ++ " UTC"


formatFixed1 : Float -> String
formatFixed1 v =
    let
        neg =
            v < 0

        av =
            abs v

        tenths =
            round (av * 10.0)

        whole =
            tenths // 10

        frac =
            modBy 10 tenths

        prefix =
            if neg && tenths > 0 then
                "-"

            else
                ""
    in
    prefix ++ String.fromInt whole ++ "." ++ String.fromInt frac


formatFixed2 : Float -> String
formatFixed2 v =
    let
        neg =
            v < 0

        av =
            abs v

        hundredths =
            round (av * 100.0)

        whole =
            hundredths // 100

        frac =
            modBy 100 hundredths

        prefix =
            if neg && hundredths > 0 then
                "-"

            else
                ""
    in
    prefix ++ String.fromInt whole ++ "." ++ pad2 frac


formatDelta : Float -> String
formatDelta deltaSec =
    let
        absSec =
            abs deltaSec

        sign =
            if deltaSec >= 0 then
                "+"

            else
                "-"
    in
    if absSec < 90 then
        "NOW"

    else if absSec < 3600 then
        sign ++ String.fromInt (round (absSec / 60.0)) ++ " MIN"

    else if absSec < 86400 * 2 then
        sign ++ formatFixed1 (absSec / 3600.0) ++ " HRS"

    else if absSec < 86400 * 365.25 then
        sign ++ formatFixed1 (absSec / 86400.0) ++ " DAYS"

    else
        sign ++ formatFixed1 (absSec / (86400.0 * 365.25)) ++ " YRS"
