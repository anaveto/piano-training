/// How many of 1,000 pieces have a rhythm, or so many notes of the right hand against so many of the left: counted in 6,766 pieces of the app by
/// tools/make-rhythm.py, the changes of tempo in 722 movements.
let rhythmUses = """
    quarters 846.3; eighths 758.9; rests 557.8; ties 544.8; dotted 455.2; syncopes 388.3; offbeats 356.0; dotted8 345.8; sixteenths 320.4; mixed 307.7; slower 260.4;
    rests16 195.8; triplets 161.1; atempo 159.3; syncopes16 142.9; compound 133.5; tripletmixed 97.0; compound16 73.2; compoundrests 66.8; changing 65.0; thirtyseconds 62.8;
    3v2 62.8; 2v3 55.9; faster 49.9; waves 49.9; alone 49.9; swing 45.8; sixes 45.7; swingoff 44.2; tresillo 40.1; charleston 37.1; bigtriplets 35.3; habanera 30.0;
    siciliano 29.0; duplets 13.4; fives 13.3; 3v4 9.9; 4v3 9.3; cinquillo 6.7; hemiola8 6.1; five4 5.5; hemiola 4.3; 5v2 3.7; uneven 3.5; sevens 1.3; 5v3 1.3; 2v5 1.0;
    8v3 1.0; 9v2 0.9; 3v5 0.7; bossa 0.4; 3v8 0.4; 5v4 0.4; 11v6 0.3; 10v3 0.3; 4v5 0.3; 11v2 0.3; 2v9 0.3; 9v8 0.3; son32 0.3; 15v4 0.1; 5v6 0.1; 13v4 0.1; 17v2 0.1;
    3v16 0.1; 7v2 0.1; son23 0.1
    """

/// What there are extracts of real pieces for.
let rhythmsInPieces: Set<String> = ["quarters", "eighths", "rests", "ties", "dotted", "syncopes", "offbeats", "dotted8", "sixteenths", "mixed", "rests16", "triplets", "syncopes16", "compound", "tripletmixed", "compound16", "compoundrests", "thirtyseconds", "3v2", "2v3", "swing", "sixes", "swingoff", "tresillo", "charleston", "bigtriplets", "habanera", "siciliano", "duplets", "fives", "3v4", "4v3", "cinquillo", "hemiola8", "five4", "hemiola", "uneven"]
