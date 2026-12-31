/// How many of 1,000 pieces have a rhythm, or so many notes of the right hand against so many of the left: counted in 6,991 pieces of the app by
/// tools/make-rhythm.py, the changes of tempo in 722 movements.
let rhythmUses = """
    quarters 849.2; eighths 761.7; rests 555.7; ties 549.0; dotted 457.4; syncopes 393.2; offbeats 356.5; dotted8 345.6; sixteenths 317.1; mixed 306.4; slower 260.4;
    rests16 193.8; atempo 159.3; triplets 158.8; syncopes16 143.8; compound 131.3; tripletmixed 95.8; compound16 71.9; compoundrests 65.8; changing 64.7; 3v2 62.2;
    thirtyseconds 61.7; 2v3 54.9; faster 49.9; waves 49.9; alone 49.9; sixes 44.5; tresillo 41.3; charleston 37.9; bigtriplets 35.8; swing 32.9; swingoff 31.0; habanera 30.0;
    siciliano 28.0; duplets 13.4; fives 13.3; 3v4 9.9; 4v3 9.0; cinquillo 7.2; hemiola8 5.9; five4 5.3; hemiola 4.4; uneven 4.0; 5v2 3.6; bossa 2.0; son32 1.9; son23 1.7;
    sevens 1.3; 5v3 1.3; 2v5 1.0; 8v3 1.0; 9v2 0.9; 3v5 0.7; rumba32 0.7; 3v8 0.4; 5v4 0.4; 11v6 0.3; 11v2 0.3; 2v9 0.3; 4v5 0.3; 10v3 0.3; 9v8 0.3; 3v16 0.1; 7v2 0.1;
    15v4 0.1; 5v6 0.1; 13v4 0.1; 17v2 0.1
    """

/// What there are extracts of real pieces for.
let rhythmsInPieces: Set<String> = ["quarters", "eighths", "rests", "ties", "dotted", "syncopes", "offbeats", "dotted8", "sixteenths", "mixed", "slower", "rests16", "atempo", "triplets", "syncopes16", "compound", "tripletmixed", "compound16", "compoundrests", "changing", "3v2", "thirtyseconds", "2v3", "alone", "faster", "waves", "sixes", "tresillo", "charleston", "bigtriplets", "swing", "swingoff", "habanera", "siciliano", "duplets", "fives", "3v4", "4v3", "cinquillo", "hemiola8", "five4", "hemiola", "uneven", "5v2", "bossa", "son32", "son23", "5v3", "sevens", "8v3", "2v5", "9v2", "3v5", "rumba32", "5v4", "4v5"]
/// Those that only one hand has there: 0 the right one, 1 the left one.
let rhythmsOfOneHand: [String: Int] = ["sevens": 0]
