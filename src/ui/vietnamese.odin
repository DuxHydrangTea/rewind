package ui

import "core:unicode"

// Shared Vietnamese base mapping for the font and accent-insensitive search.
UI_VI_GROUPS :: [?]string{
	"AÀÁẢÃẠ","ĂẰẮẲẴẶ","ÂẦẤẨẪẬ",
	"EÈÉẺẼẸ","ÊỀẾỂỄỆ",
	"IÌÍỈĨỊ","OÒÓỎÕỌ","ÔỒỐỔỖỘ","ƠỜỚỞỠỢ",
	"UÙÚỦŨỤ","ƯỪỨỬỮỰ","YỲÝỶỸỴ",
}
UI_VI_BASE :: [?]u8{'A','A','A','E','E','I','O','O','O','U','U','Y'}
UI_VI_SHAPE :: [?]u8{0,1,2,0,2,0,0,2,3,0,3,0}

Vietnamese_Parts :: proc(r:rune) -> (u8,u8,u8) {
	u:=unicode.to_upper(r)
	if u=='Đ' { return 'D',4,0 }
	groups,bases,shapes:=UI_VI_GROUPS,UI_VI_BASE,UI_VI_SHAPE
	for word,i in groups {
		n:u8
		for cp in word {
			if cp==u { return bases[i],shapes[i],n }
			n+=1
		}
	}
	if u>0 && u<127 { return u8(u),0,0 }
	return ' ',0,0
}
