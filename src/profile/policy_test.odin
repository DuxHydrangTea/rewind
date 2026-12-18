package profile

import "core:testing"

@(test)
lexical_hints_do_not_follow_paths :: proc(t:^testing.T) {
    testing.expect(t,valid_absolute_hint("/tmp/a"))
    testing.expect(t,valid_absolute_hint("/tmp/a\nb"))
    for rejected in ([8]string{"","/","relative/a","/tmp//a","/tmp/a/","/tmp/./a","/tmp/../a","/tmp/\x00a"}) {
        testing.expect(t,!valid_absolute_hint(rejected),rejected)
    }
    longest:[MAX_DISPLAY_PATH+1]u8
    for &b,i in longest { b='x' if i>0 else '/' }
    testing.expect(t,valid_absolute_hint(string(longest[:MAX_DISPLAY_PATH])))
    testing.expect(t,!valid_absolute_hint(string(longest[:])))
    testing.expect(t,valid_slug("lan13-4"))
    testing.expect(t,valid_slug("0"))
    for rejected in ([7]string{"","-a","a_b","A","a/b","a b","cà"}) {
        testing.expect(t,!valid_slug(rejected),rejected)
    }
    max_name:[49]u8
    for &b in max_name { b='a' }
    testing.expect(t,valid_slug(string(max_name[:48])))
    testing.expect(t,!valid_slug(string(max_name[:])))
}

@(test)
descriptor_hint_is_not_descriptor_identity :: proc(t:^testing.T) {
    testing.expect(t,valid_fd_hint("/proc/self/fd/3"))
    testing.expect(t,valid_fd_hint("/proc/self/fd/201"))
    testing.expect(t,valid_fd_hint("/proc/self/fd/999999999"))
    for rejected in ([8]string{"","/proc/self/fd/0","/proc/self/fd/2","/proc/self/fd/03",
                               "/proc/self/fd/1000000000","/proc/self/fd/3/",
                               "/proc/self/fd/3x","/proc/123/fd/3"}) {
        testing.expect(t,!valid_fd_hint(rejected),rejected)
    }
}

@(test)
launcher_claims_fail_closed :: proc(t:^testing.T) {
    build:="rewind-lan-13"
    path:="/vault/profiles/quiet-4/save"
    testing.expect(t,infer_kind(false,"/tmp/legacy","","","",build)==.Default)
    testing.expect(t,infer_kind(true,"","quiet-4","named",build,build)==.Disabled)
    testing.expect(t,infer_kind(true,path,"quiet-4","named",build,build)==.Named)
    testing.expect(t,infer_kind(true,path,"quiet-4","snapshot",build,build)==.Snapshot)
    testing.expect(t,infer_kind(true,path,"quiet-4","recovery",build,build)==.Recovery)
    testing.expect(t,infer_kind(true,path,"quiet-4","private",build,build)==.Unknown)
    testing.expect(t,infer_kind(true,path,"quiet-4","named","rewind-lan-12",build)==.Unknown)
    testing.expect(t,infer_kind(false,path,"quiet-4","named",build,build)==.Unknown)
    testing.expect(t,infer_kind(true,"/a","quiet-4","named",build,build)==.Unknown)
    testing.expect(t,infer_kind(true,path,"quiet-5","named",build,build)==.Unknown)
    testing.expect(t,infer_kind(true,"/vault/fake-profiles/quiet-4/save","quiet-4","named",build,build)==.Unknown)
    testing.expect(t,infer_kind(true,"/profiles/quiet-4/save","quiet-4","named",build,build)==.Named)
}

@(test)
display_escapes_unsafe_bytes_without_partial_tokens :: proc(t:^testing.T) {
    out:[40]u8
    n:=escape_display(out[:],"A\\\n\x1b%à")
    testing.expect(t,string(out[:n])=="A\\x5C\\x0A\\x1B%\\xC3\\xA0")
    tiny:=[3]u8{1,2,3}
    testing.expect(t,escape_display(tiny[:],"\n")==0 && tiny==[3]u8{1,2,3})
}

@(test)
campaign_names_preserve_old_save_paths :: proc(t:^testing.T) {
    testing.expect(t,CAMPAIGN_SUSPEND=="campaign-suspend")
    testing.expect(t,difficulty_name(0)=="standard" && difficulty_name(1)=="assist" && difficulty_name(2)=="hard")
    testing.expect(t,difficulty_name(-1)=="" && difficulty_name(3)=="")
    testing.expect(t,suspend_leaf(.Latest)=="latest.suspend")
    testing.expect(t,suspend_leaf(.Previous)=="previous.suspend")
    testing.expect(t,suspend_leaf(.Auto)=="auto.suspend")
    testing.expect(t,suspend_leaf(Revision(3))=="")
}
