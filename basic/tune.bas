10 REM TUNE.BAS: a short tune of our own for PLAY, on the OO-1's sound card
20 REM Four phrases in music foreground (MF): each PLAY waits for its notes.
30 REM The notes are PLAY's language: a letter a note, > and < an octave up or down,
40 REM a number after a note its length (4 a quarter, 2 a half; L8 sets eighths).
50 CLS: PRINT "TUNE: four phrases, each up an arpeggio and down again"
60 PLAY "MF T132 O4 L8"
70 FOR P=1 TO 4
80 READ A$: PRINT "Phrase";P;": ";A$
90 PLAY A$
100 NEXT P
110 PRINT "The end."
120 END
130 DATA "C E G > C < B G E4", "D F A > D < C A F4"
140 DATA "E G B > E < D B G4", "C G E C < G > C2"
