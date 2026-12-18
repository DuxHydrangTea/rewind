package main

import rl "vendor:raylib"

// Five-bit rows, drawn directly as runs of squares. No font or sprite asset.
ALPHABET :: [?][7]u8 {
	{14,17,17,31,17,17,17}, {30,17,17,30,17,17,30}, {15,16,16,16,16,16,15},
	{30,17,17,17,17,17,30}, {31,16,16,30,16,16,31}, {31,16,16,30,16,16,16},
	{15,16,16,23,17,17,15}, {17,17,17,31,17,17,17}, {31,4,4,4,4,4,31},
	{7,2,2,2,2,18,12}, {17,18,20,24,20,18,17}, {16,16,16,16,16,16,31},
	{17,27,21,21,17,17,17}, {17,25,25,21,19,19,17}, {14,17,17,17,17,17,14},
	{30,17,17,30,16,16,16}, {14,17,17,17,21,18,13}, {30,17,17,30,20,18,17},
	{15,16,16,14,1,1,30}, {31,4,4,4,4,4,4}, {17,17,17,17,17,17,14},
	{17,17,17,17,17,10,4}, {17,17,17,21,21,27,17}, {17,17,10,4,10,17,17},
	{17,17,10,4,4,4,4}, {31,1,2,4,8,16,31},
	{14,17,19,21,25,17,14}, {4,12,4,4,4,4,14}, {14,17,1,2,4,8,31},
	{30,1,1,14,1,1,30}, {2,6,10,18,31,2,2}, {31,16,16,30,1,1,30},
	{14,16,16,30,17,17,14}, {31,1,2,4,8,8,8}, {14,17,17,14,17,17,14},
	{14,17,17,15,1,1,14}, {1,1,2,4,8,16,16}, {0,0,0,31,0,0,0},
	{0,0,0,0,0,0,4}, {0,0,4,0,0,4,0}, {0,4,4,31,4,4,0},
}

glyph :: proc(ch: u8, x,y,size:f32, color:rl.Color) {
	i := -1
	switch {
	case ch>='A' && ch<='Z': i=int(ch-'A')
	case ch>='0' && ch<='9': i=26+int(ch-'0')
	case ch=='/': i=36
	case ch=='-': i=37
	case ch=='.': i=38
	case ch==':': i=39
	case ch=='+': i=40
	}
	if i<0 { return }
	rows := ALPHABET
	for row,j in rows[i] {
		run: f32
		for k in 0..<6 {
			if (row << u32(k)) & 16 != 0 { run += size }
			else if run>0 {
				rl.DrawRectangleRec({x+f32(k)*size-run, y+f32(j)*size,run,size},color)
				run=0
			}
		}
	}
}

label :: proc(text:string, x,y,size:f32, color:rl.Color) {
	for i in 0..<len(text) { glyph(text[i],x+f32(i)*size*6,y,size,color) }
}

center_text :: proc(text:string, x,y,size:f32, color:rl.Color) {
	label(text,x-f32(len(text)*6-1)*size*0.5,y,size,color)
}

number :: proc(n:int,x,y,size:f32,color:rl.Color) {
	if n>=10 { number(n/10,x-6*size,y,size,color) }
	glyph('0'+u8(n%10),x,y,size,color)
}
