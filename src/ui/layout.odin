package ui

import "core:strings"

// Physical sizing policy remains independent of the app's camera or window.
// The caller supplies the letterbox scale. Caps are eight design units high.
Dense_Scale :: proc(preferred,viewport,min_cap_px:f32) -> f32 {
	if viewport<=0 { return preferred }
	return max(preferred,min_cap_px/(8*viewport))
}

Two_Lines :: struct {first,second:string,scale:f32,clipped:bool}

// Break at a real word separator when possible; otherwise break at a decoded
// glyph cluster, never between its UTF-8 bytes or a Vietnamese combining mark.
// `first` and `second` are views into the input and allocate no memory.
Wrap_Two :: proc(raw:string,preferred,width:f32) -> Two_Lines {
	s:=strings.trim_space(raw)
	out:=Two_Lines{first=s,scale=preferred}
	if s=="" || preferred<=0 || width<=0 { return out }
	total:=Measure(s,1)
	if total*preferred<=width { return out }
	word_left,word_right,best_break: int
	advance:f32
	word_span,best_span:=total,total
	last_was_space:=false
	i:=0
	for i<len(s) {
		before:=i
		g:=Decode(s,&i)
		u:=Glyph(g.base).advance
		if g.base==' ' && before>0 && i<len(s) {
			span:=max(advance,total-advance-u)
			if !last_was_space && span<word_span {
				word_span,word_left,word_right=span,before,i
			} else if last_was_space && before==word_right { word_right=i }
		}
		advance+=u
		if i<len(s) && g.base!=' ' {
			span:=max(advance,total-advance)
			if span<best_span { best_span,best_break=span,i }
		}
		last_was_space=g.base==' '
	}
	if word_left>0 { out.first,out.second=s[:word_left],s[word_right:] }
	else if best_break>0 { out.first,out.second=s[:best_break],s[best_break:] }
	span:=max(Measure(out.first,1),Measure(out.second,1))
	if span>0 { out.scale=max(preferred*0.67,min(preferred,width/span)) }
	out.clipped=span*out.scale>width+0.05
	return out
}
