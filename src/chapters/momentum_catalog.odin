package chapters

Momentum_Titles :: [5]string{
	"Brake Mark","Carry Jump","Two Lines","Echo Pivot","Workshop Flow",
}
Momentum_Titles_VI :: [5]string{
	"Vạch Hãm","Cú Nhảy Mang Đà","Hai Lối Qua","Bậc Đổi Hướng","Nhịp Xưởng",
}

Momentum_Title :: proc(index:int,vi:=false) -> string {
	names:=Momentum_Titles_VI if vi else Momentum_Titles
	return names[clamp(index,1,len(names))-1]
}
