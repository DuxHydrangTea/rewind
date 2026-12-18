package replay

import "core:fmt"
import "core:os"
import "core:testing"

@(test)
bounded_probe_and_exclusive_write :: proc(t:^testing.T) {
	dir,e:=os.mkdir_temp("","rewind-replay-test-*",context.allocator)
	if !testing.expect(t,e==nil) { return }
	defer { os.remove(dir); delete(dir) }
	path:=fmt.tprintf("%s/input.rewind",dir)
	link:=fmt.tprintf("%s/link.rewind",dir)
	defer { os.remove(link); os.remove(path) }

	input := [?]byte{2}
	h:=native_header(MAGIC_CAMPAIGN,0,0,false,5,0,99,nil,nil,input[:])
	if !testing.expect(t,write_exclusive(path,false,h[:],input[:])==nil) { return }
	testing.expect(t,write_exclusive(path,false,input[:])==.Exist)
	if testing.expect(t,os.symlink(path,link)==nil) {
		bad,_,msg:=open_bounded(link,NATIVE_HEAD,MAX_PACKET)
		testing.expect(t,bad==nil && msg=="not a regular bounded replay")
	}
	bad,_,msg:=open_bounded(path,NATIVE_HEAD-1,NATIVE_HEAD)
	testing.expect(t,bad==nil && msg=="not a regular bounded replay")
	f,size,reason:=open_bounded(path,NATIVE_HEAD,MAX_PACKET)
	if !testing.expect(t,f!=nil && reason=="") { return }
	defer os.close(f)
	stamp:Native_Stamp
	testing.expect(t,read_native_stamp(f,size,&stamp)=="" && stamp.h==h && size==NATIVE_HEAD+1)

	buf:[1]byte
	testing.expect(t,read_exact(f,buf[:]) && buf==input)
	testing.expect(t,!read_exact(f,buf[:])) // no accidental append/reallocation
	second,open_error:=os.open(path,{.Write})
	if !testing.expect(t,open_error==nil) { return }
	testing.expect(t,os.truncate(second,size+1)==nil)
	os.close(second)
	same,stat_error:=same_size(f,size)
	testing.expect(t,stat_error==nil && !same)
}
