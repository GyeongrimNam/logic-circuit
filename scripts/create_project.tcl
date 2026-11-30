# Vivado 2020.1 프로젝트 생성·갱신 스크립트
#
# 소스는 복사하지 않고 저장소의 원본 파일을 직접 참조합니다. 생성물은 모두 <저장소>/vivado/ 아래에만
# 만들어지며(.gitignore 대상), 재생성해도 rtl/, tb/, constraints/ 의 원본 파일은 변경되지 않습니다.
#
# 사용법
#   Vivado Tcl Console (경로 구분자는 / 사용)
#     cd C:/work/logic-circuit
#     source scripts/create_project.tcl                          ;# 프로젝트 새로 생성 (기존 vivado/ 프로젝트는 삭제 후 재생성)
#     set SA_ARGS {mode=update}; source scripts/create_project.tcl  ;# 열려 있는 프로젝트에 파일 추가·삭제만 반영
#   배치 모드 (Windows의 vivado.bat가 key=value를 key value로 쪼개 전달해도 인식함)
#     vivado -mode batch -source scripts/create_project.tcl -tclargs top=home_standalone_top sim_top=tb_home
#
# 인자 (key=value, 공백 없이)
#   mode=create|update   create(기본): 프로젝트 재생성 / update: 소스 목록과 설정만 갱신 (합성·구현 결과 유지)
#   top=<모듈>           Design Top (기본 home_standalone_top). update에서는 지정한 경우에만 변경
#   sim_top=<모듈>       Simulation Top (기본 tb_home). update에서는 지정한 경우에만 변경
#   part=<파트>          FPGA 파트 (기본 xc7s75fgga484-1, HOME.md 기준)
#   name=<이름>          프로젝트 이름 (기본 logic-circuit)
#   dir=<경로>           프로젝트 폴더 (기본 <저장소>/vivado)
#
# 소스 등록 규칙
#   sources_1  rtl/ 아래 *.v *.sv *.vh *.svh (하위 폴더 포함)
#   sim_1      tb/tb_*.v 와 tb/common/ 의 *.v *.vh (tb/harness/ 등 그 밖의 하위 폴더는 제외)
#   constrs_1  constraints/*.xdc 전체를 등록하되 Top에 맞는 XDC 하나만 활성화
#              (home_standalone_top -> home_standalone.xdc, smart_apartment_top -> smart_apartment.xdc)
# Tcl 8.5 호환 문법만 사용 (Vivado 2020.1)

namespace eval ::sa_prj {
    variable script [info script]
    variable cfg
    array set cfg {
        mode    create
        name    logic-circuit
        part    xc7s75fgga484-1
        top     home_standalone_top
        sim_top tb_home
        dir     {}
    }
    variable given {}
    # Top별 활성화할 XDC (목록에 없는 Top은 모든 XDC를 활성화하고 경고)
    variable xdc_map {home_standalone_top home_standalone.xdc smart_apartment_top smart_apartment.xdc}
}

proc ::sa_prj::fail {msg} {
    puts "ERROR: \[create_project.tcl\] $msg"
    error "create_project.tcl: $msg"
}

proc ::sa_prj::parse_args {} {
    variable cfg
    variable given
    set tokens {}
    if {[info exists ::argv]}    { set tokens [concat $tokens $::argv] }
    if {[info exists ::SA_ARGS]} { set tokens [concat $tokens $::SA_ARGS] }
    set keys {mode top sim_top part name dir}
    set clean {}
    foreach t $tokens { lappend clean [string trim $t "\"' "] }
    set n [llength $clean]
    for {set i 0} {$i < $n} {incr i} {
        set t [lindex $clean $i]
        if {[regexp {^(mode|top|sim_top|part|name|dir)=(.*)$} $t -> k v]} {
            set cfg($k) $v
            lappend given $k
        } elseif {[lsearch -exact $keys $t] >= 0 && $i + 1 < $n} {
            # Windows의 vivado.bat는 key=value의 '='를 공백으로 바꿔 "key value" 두 토큰으로 전달함
            set cfg($t) [lindex $clean [expr {$i + 1}]]
            lappend given $t
            incr i
        }
    }
    if {$cfg(mode) ne "create" && $cfg(mode) ne "update"} {
        fail "mode는 create 또는 update여야 합니다: $cfg(mode)"
    }
}

# dir 아래 patterns에 맞는 파일 목록 (recursive=1이면 하위 폴더 포함)
proc ::sa_prj::find_files {dir patterns recursive} {
    set out {}
    if {![file isdirectory $dir]} { return $out }
    foreach f [glob -nocomplain -directory $dir -types f {*}$patterns] {
        lappend out [file normalize $f]
    }
    if {$recursive} {
        foreach d [glob -nocomplain -directory $dir -types d *] {
            set out [concat $out [find_files $d $patterns 1]]
        }
    }
    return [lsort -unique $out]
}

# parent 폴더 안(또는 같은 경로)에 child가 있는가
proc ::sa_prj::is_inside {child parent} {
    set c [string tolower [file normalize $child]]
    set p [string tolower [file normalize $parent]]
    return [expr {$c eq $p || [string first "$p/" $c] == 0}]
}

proc ::sa_prj::module_exists {files top} {
    foreach f $files {
        if {[file extension $f] ni {.v .sv}} { continue }
        set fh [open $f r]
        set txt [read $fh]
        close $fh
        if {[regexp -line "^\\s*module\\s+$top\\M" $txt]} { return 1 }
    }
    return 0
}

proc ::sa_prj::collect {root} {
    variable design_files
    variable header_files
    variable sim_files
    variable xdc_files
    set all [find_files "$root/rtl" {*.v *.sv *.vh *.svh} 1]
    set design_files {}
    set header_files {}
    foreach f $all {
        lappend design_files $f
        if {[file extension $f] in {.vh .svh}} { lappend header_files $f }
    }
    set sim_files [lsort -unique [concat [find_files "$root/tb" {tb_*.v} 0] \
                                         [find_files "$root/tb/common" {*.v *.vh} 0]]]
    foreach f $sim_files {
        if {[file extension $f] eq ".vh"} { lappend header_files $f }
    }
    set xdc_files [find_files "$root/constraints" {*.xdc} 0]
    if {[llength $design_files] == 0} { fail "rtl/ 에서 소스 파일을 찾지 못했습니다: $root/rtl" }
}

# 프로젝트 폴더 삭제·덮어쓰기 안전 검사
proc ::sa_prj::check_project_dir {root dir name} {
    foreach sub {rtl tb constraints scripts} {
        if {[is_inside "$root/$sub" $dir]} {
            fail "프로젝트 폴더($dir)가 소스 폴더($root/$sub)를 포함합니다. 다른 경로를 지정하십시오."
        }
    }
    if {[is_inside $root $dir]} { fail "프로젝트 폴더가 저장소 루트를 포함합니다: $dir" }
    if {[file exists $dir]} {
        if {![file isdirectory $dir]} { fail "프로젝트 경로가 폴더가 아닙니다: $dir" }
        if {[llength [glob -nocomplain -directory $dir *]] > 0 && ![file exists "$dir/$name.xpr"]} {
            fail "$dir 는 비어 있지 않고 $name.xpr 도 없어 Vivado 프로젝트 폴더로 보이지 않습니다. 삭제하지 않고 중단합니다."
        }
    }
}

proc ::sa_prj::current_dir {} {
    set cp ""
    catch {set cp [current_project]}
    if {$cp eq ""} { return "" }
    return [file normalize [get_property DIRECTORY [current_project]]]
}

# Top에 맞는 XDC만 활성화
proc ::sa_prj::apply_xdc {top} {
    variable xdc_map
    variable xdc_files
    set want ""
    if {[dict exists $xdc_map $top]} { set want [dict get $xdc_map $top] }
    set active {}
    foreach f $xdc_files {
        set obj [get_files -of_objects [get_filesets constrs_1] $f]
        set_property used_in_synthesis true $obj
        set_property used_in_implementation true $obj
        if {$want eq "" || [file tail $f] eq $want} {
            set_property is_enabled true $obj
            lappend active $f
        } else {
            set_property is_enabled false $obj
        }
    }
    if {$want eq ""} {
        puts "WARNING: \[create_project.tcl\] Top '$top' 에 대응하는 XDC가 정해져 있지 않아 모든 XDC를 활성화했습니다. 핀 충돌 여부를 확인하십시오."
    }
    if {[llength $active] == 1} {
        set_property target_constrs_file [lindex $active 0] [current_fileset -constrset]
    }
    return $active
}

proc ::sa_prj::apply_settings {root set_tops} {
    variable cfg
    variable header_files
    variable design_files
    variable sim_files

    set_property target_language Verilog [current_project]
    set_property simulator_language Mixed [current_project]

    foreach f $header_files {
        set_property file_type {Verilog Header} [get_files $f]
    }
    set_property include_dirs [list "$root/rtl/common"] [get_filesets sources_1]
    set_property include_dirs [list "$root/rtl/common" "$root/tb/common"] [get_filesets sim_1]

    if {$set_tops} {
        if {![module_exists $design_files $cfg(top)]} {
            fail "Design Top 모듈 '$cfg(top)' 을 rtl/ 에서 찾을 수 없습니다."
        }
        set_property top $cfg(top) [get_filesets sources_1]
        if {![module_exists $sim_files $cfg(sim_top)]} {
            fail "Simulation Top 모듈 '$cfg(sim_top)' 을 tb/ 에서 찾을 수 없습니다."
        }
        set_property top $cfg(sim_top) [get_filesets sim_1]
        set_property top_lib xil_defaultlib [get_filesets sim_1]
    }
    # TB가 $finish로 끝나므로 끝까지 실행
    set_property -name {xsim.simulate.runtime} -value {-all} -objects [get_filesets sim_1]

    set top [get_property top [get_filesets sources_1]]
    set active [apply_xdc $top]
    update_compile_order -fileset sources_1
    update_compile_order -fileset sim_1
    return [list $top $active]
}

# 파일시스템의 목록과 프로젝트 등록 목록을 맞춤 (update 모드)
proc ::sa_prj::sync_fileset {fs disk_files} {
    set registered {}
    foreach f [get_files -quiet -of_objects [get_filesets $fs]] {
        lappend registered [file normalize [get_property NAME $f]]
    }
    set add {}
    foreach f $disk_files {
        if {[lsearch -exact $registered $f] < 0} { lappend add $f }
    }
    set remove {}
    foreach f $registered {
        if {[lsearch -exact $disk_files $f] < 0} { lappend remove $f }
    }
    if {[llength $remove] > 0} {
        remove_files -fileset $fs $remove
    }
    if {[llength $add] > 0} {
        add_files -norecurse -fileset $fs $add
    }
    return [list [llength $add] [llength $remove]]
}

proc ::sa_prj::main {} {
    variable script
    variable cfg
    variable given
    variable design_files
    variable sim_files
    variable xdc_files

    if {$script eq ""} { fail "스크립트 경로를 알 수 없습니다. source 명령으로 실행하십시오." }
    parse_args
    set root [file normalize [file join [file dirname [file normalize $script]] ..]]
    if {![file isdirectory "$root/rtl"]} { fail "저장소 루트를 찾지 못했습니다: $root" }
    if {$cfg(dir) eq ""} { set dir "$root/vivado" } else { set dir [file normalize $cfg(dir)] }
    if {![string match "2020.1*" [version -short]]} {
        puts "WARNING: \[create_project.tcl\] Vivado [version -short] 입니다. 이 프로젝트는 2020.1 기준입니다."
    }
    collect $root
    puts "INFO: \[create_project.tcl\] repo=$root project=$dir mode=$cfg(mode)"

    if {$cfg(mode) eq "create"} {
        check_project_dir $root $dir $cfg(name)
        catch {close_project}
        file mkdir $dir
        create_project -force $cfg(name) $dir -part $cfg(part)
        add_files -norecurse -fileset sources_1 $design_files
        add_files -norecurse -fileset sim_1 $sim_files
        if {[llength $xdc_files] > 0} { add_files -norecurse -fileset constrs_1 $xdc_files }
        set res [apply_settings $root 1]
        set summary "생성"
    } else {
        set xpr "$dir/$cfg(name).xpr"
        if {[current_dir] ne $dir} {
            if {![file exists $xpr]} { fail "프로젝트가 없습니다: $xpr  (mode=create로 먼저 생성하십시오)" }
            catch {close_project}
            open_project $xpr
        }
        set a [sync_fileset sources_1 $design_files]
        set b [sync_fileset sim_1 $sim_files]
        set c [sync_fileset constrs_1 $xdc_files]
        puts "INFO: \[create_project.tcl\] 변경 (추가/삭제): sources_1 $a, sim_1 $b, constrs_1 $c"
        # update에서는 Top을 사용자가 지정한 경우에만 변경
        if {[lsearch -exact $given top] >= 0 || [lsearch -exact $given sim_top] >= 0} {
            if {[lsearch -exact $given top] < 0}     { set cfg(top) [get_property top [get_filesets sources_1]] }
            if {[lsearch -exact $given sim_top] < 0} { set cfg(sim_top) [get_property top [get_filesets sim_1]] }
            set res [apply_settings $root 1]
        } else {
            set res [apply_settings $root 0]
        }
        set summary "갱신"
    }

    puts "INFO: \[create_project.tcl\] 프로젝트 $summary 완료"
    puts "  파트        : [get_property part [current_project]]"
    puts "  Design Top  : [get_property top [get_filesets sources_1]]"
    puts "  Sim Top     : [get_property top [get_filesets sim_1]]"
    puts "  활성 XDC    : [lindex $res 1]"
    puts "  등록 파일   : sources_1 [llength [get_files -quiet -of_objects [get_filesets sources_1]]], sim_1 [llength [get_files -quiet -of_objects [get_filesets sim_1]]], constrs_1 [llength [get_files -quiet -of_objects [get_filesets constrs_1]]]"
    puts "  프로젝트    : $dir/$cfg(name).xpr"
}

::sa_prj::main
