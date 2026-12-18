package replay

import "core:os"

// Reject non-regular/oversized files before a body allocation. Opening is
// nonblocking even if a different object appears between lstat and open.
open_bounded :: proc(path:string, min_exclusive,max_inclusive:i64) -> (^os.File,i64,string) {
	info,e:=os.lstat(path,context.allocator)
	if e!=nil { return nil,0,"cannot read replay file" }
	defer os.file_info_delete(info,context.allocator)
	if info.type!=.Regular || info.size<=min_exclusive || info.size>max_inclusive {
		return nil,0,"not a regular bounded replay"
	}
	f,open_err:=os.open(path,{.Read,.Non_Blocking})
	if open_err!=nil { return nil,0,"cannot open replay file" }
	fi,ferr:=os.fstat(f,context.allocator)
	if ferr!=nil { os.close(f); return nil,0,"cannot read replay metadata" }
	defer os.file_info_delete(fi,context.allocator)
	if fi.type!=.Regular || !os.same_file(info,fi) || fi.size!=info.size {
		os.close(f)
		return nil,0,"file changed while opening"
	}
	return f,fi.size,""
}

read_native_stamp :: proc(f:^os.File,size:i64,p:^Native_Stamp) -> string {
	p^=Native_Stamp{size=size}
	if !read_exact(f,p.h[:]) { return "unknown replay format" }
	if has_meta(get_u32(p.h[:],0)) && !read_exact(f,p.meta[:]) { return "invalid scoped replay metadata" }
	return ""
}

read_exact :: proc(f:^os.File,out:[]byte) -> bool {
	n,e:=os.read_full(f,out)
	return e==nil && n==len(out)
}

same_size :: proc(f:^os.File,size:i64) -> (bool,os.Error) {
	fi,e:=os.fstat(f,context.allocator)
	if e!=nil { return false,e }
	defer os.file_info_delete(fi,context.allocator)
	return fi.size==size,nil
}

// Only an explicit new destination. The caller decides whether to sync;
// named profile staging/replacement is deliberately outside the codec.
write_exclusive :: proc(path:string,sync:bool,parts:..[]byte) -> os.Error {
	f,e:=os.open(path,{.Write,.Create,.Excl},{.Read_User,.Write_User})
	if e!=nil { return e }
	for bytes in parts {
		n,w:=os.write(f,bytes)
		if w!=nil || n!=len(bytes) {
			os.close(f)
			os.remove(path)
			return .Short_Write
		}
	}
	synced:=os.Error(nil)
	if sync { synced=os.sync(f) }
	closed:=os.close(f)
	if synced!=nil || closed!=nil {
		os.remove(path)
		return .Short_Write
	}
	return nil
}
