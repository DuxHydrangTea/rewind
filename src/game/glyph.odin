package game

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

// Precompute contiguous horizontal runs in every 5×7 glyph. For an
// opaque glyph on the integer pixel grid, coalesce vertically adjacent
// identical spans too; translucent or fractional geometry keeps exact old runs.
Glyph_Span :: struct {row,tail,len,height:u8}
Glyph_Spans :: struct {spans:[21]Glyph_Span,count:int}
glyph_normal,glyph_opaque:[len(ALPHABET)]Glyph_Spans
glyph_cached:bool

glyph_init :: proc() {
	if glyph_cached { return }
	rows := ALPHABET
	for font,idx in rows {
		h:=&glyph_normal[idx]
		v:=&glyph_opaque[idx]
		for row,y in font {
			length:u8
			for x in 0..<6 {
				if (row << u32(x)) & 16 != 0 { length+=1 }
				else if length>0 {
					h.spans[h.count]={u8(y),u8(x),length,1}
					h.count+=1
					length=0
				}
			}
		}
		used:[21]bool
		for q,i in h.spans[:h.count] {
			if used[i] { continue }
			s:=q
			for k in i+1..<h.count {
				b:=h.spans[k]
				if b.row>s.row+s.height { break }
				if !used[k] && b.row==s.row+s.height && b.tail==s.tail && b.len==s.len {
					used[k]=true
					s.height+=1
				}
			}
			v.spans[v.count]=s
			v.count+=1
		}
	}
	glyph_cached=true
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
	if perf_reference_render { glyph_reference(i,x,y,size,color); return }
	glyph_init()
	spans:=&glyph_normal[i]
	if color.a==255 && size>0 && abs(x)<1_000_000 && abs(y)<1_000_000 &&
	   x==f32(i32(x)) && y==f32(i32(y)) && size==f32(i32(size)) {
		spans=&glyph_opaque[i]
	}
	widths:[6]f32
	for j in 1..<len(widths) { widths[j]=widths[j-1]+size }
	for q in spans.spans[:spans.count] {
		w:=widths[q.len]
		rl.DrawRectangleRec({x+f32(q.tail)*size-w,y+f32(q.row)*size,w,size*f32(q.height)},color)
	}
}

glyph_reference :: proc(i:int,x,y,size:f32,color:rl.Color) {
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
