10 REM SUNSET13.BAS: a picture in SCREEN 13, the OO-1's 640 x 480 in 256 colours
20 REM SCREEN 13 has SCREEN 10's palette: 0-15 the CGA colours, then colour
30 REM 16 + 40*R + 5*G + B for red 0-5, green 0-7 and blue 0-4.
40 REM A sky in twelve bands, a sun on the horizon, the sea and the sun's path on it.
50 KEY OFF: SCREEN 13: CLS
60 FOR K=0 TO 11
70 R=K\2: G=K MOD 2+K\4: B=4-K\3
80 LINE (0,K*25)-(639,K*25+24),16+40*R+5*G+B,BF
90 NEXT K
100 CIRCLE (320,300),80,252: PAINT (320,260),252,252
110 FOR K=0 TO 8
120 LINE (0,300+K*20)-(639,319+K*20),16+5*(2-K\4)+4-K\3,BF
130 NEXT K
140 FOR K=0 TO 8
150 W=64-K*7: LINE (320-W,306+K*20)-(320+W,309+K*20),252,BF
160 NEXT K
170 LOCATE 2,32: PRINT "Sunset, SCREEN 13"
180 LOCATE 29,26: PRINT "Press a key for the text screen";
190 A$=INPUT$(1)
200 SCREEN 0: WIDTH 80: KEY ON: END
