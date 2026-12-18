package game

import "core:fmt"
import "core:strings"
import profile "../profile"

verify_version_catalogue :: proc() {
	d:profile.Version_Catalogue
	assert(profile.version_catalogue_decode("REWIND_VERSIONS\t1\n7\tmissing-archive\tdist\n105\tverified\tpackage\n12\tmismatch\tdist\n",&d))
	assert(d.count==3 && d.rows[0].round==105 && d.rows[1].round==12 && d.rows[2].round==7)
	assert(d.rows[0].source==.Package && d.rows[1].status==.Mismatch)
	assert(profile.version_catalogue_decode(profile.VERSION_HEADER,&d) && d.count==0)
	failures:=[]string{
		"REWIND_VERSIONS\t2\n",
		"REWIND_VERSIONS\t1\n07\tverified\tdist\n",
		"REWIND_VERSIONS\t1\n7\tverified\tdist\n7\tunknown\tpackage\n",
		"REWIND_VERSIONS\t1\n7\tverified\t/home/private/\n",
		"REWIND_VERSIONS\t1\n7\tlaunch\tdist\n",
		"REWIND_VERSIONS\t1\n7\tverified\tdist\x00\n",
		"REWIND_VERSIONS\t1\n7\tverified\tdist",
	}
	for row in failures { assert(!profile.version_catalogue_decode(row,&d) && d.count==0) }
	v:Version_Catalogue_View
	v.data.count=profile.VERSION_ROWS
	for &row,i in v.data.rows { row={profile.VERSION_ROWS-i,.Verified,.Dist} }
	version_catalogue_refilter(&v)
	for _ in 0..<80 { version_catalogue_move(&v,1) }
	assert(v.count==64 && v.selected==63 && v.scroll==57)
	v.query,v.query_n={'5','1',0,0},2
	version_catalogue_refilter(&v)
	r,ok:=version_catalogue_selected(&v)
	assert(ok && v.count==1 && r.round==51 && v.scroll==0)
	v.query,v.query_n={'9','9','9','9'},4
	version_catalogue_refilter(&v)
	_,ok=version_catalogue_selected(&v)
	assert(!ok && v.count==0)
	for s in profile.Version_Status {
		assert(version_catalogue_preview_copyable({18,s,.Dist})==(s==.Verified))
	}
	buf:[104]u8
	cmd:=version_catalogue_preview_command(buf[:],17)
	assert(cmd=="python3 scripts/rewind_versions.py preview rewind-lan-17 --profile ten-ho-so --new")
	assert(!strings.contains(cmd,"--confirm") && version_catalogue_preview_command(buf[:],0)=="")
	fmt.println("PASS R18 catalogue UI: bounded typed snapshots, canonical sort/filter, no launch/copy for nonverified rows")
}
