// seticon - v1.9 (build tool, runs under Windows or Wine)
// Replaces the icon of an exe: writes each image of an .ico as RT_ICON and
// rewrites the named icon group (mpv uses "IDI_ICON1" for its window/taskbar icon).
//
//   seticon <target.exe> <icon.ico> [group-name]
//   seticon <target.exe> <compiled.res>            copies every resource (icon, version) into the exe
package main

import (
	"bytes"
	"encoding/binary"
	"fmt"
	"os"
	"strings"
	"syscall"
	"unsafe"
)

var (
	k32    = syscall.NewLazyDLL("kernel32.dll")
	begin  = k32.NewProc("BeginUpdateResourceW")
	update = k32.NewProc("UpdateResourceW")
	end    = k32.NewProc("EndUpdateResourceW")
)

const (
	rtIcon      = 3
	rtGroupIcon = 14
	langEnUS    = 1033
)

type entry struct {
	W, H, Colors, Reserved uint8
	Planes, BitCount       uint16
	Size, Offset           uint32
}

func wstr(s string) uintptr {
	p, _ := syscall.UTF16PtrFromString(s)
	return uintptr(unsafe.Pointer(p))
}

func die(f string, a ...any) {
	fmt.Fprintf(os.Stderr, f+"\n", a...)
	os.Exit(1)
}

// fromRes copies all resources of a .res file (made by rc.exe) into the target.
func fromRes(target, file string) {
	b, err := os.ReadFile(file)
	if err != nil {
		die("%v", err)
	}
	h, _, e := begin.Call(wstr(target), 0)
	if h == 0 {
		die("BeginUpdateResource: %v", e)
	}
	le := binary.LittleEndian
	align := func(n int) int { return (n + 3) &^ 3 }
	// A type or name is 0xFFFF and a number, or a zero-terminated UTF-16 string.
	// Returns what UpdateResource wants and the position after it.
	ident := func(p int) (uintptr, int) {
		if le.Uint16(b[p:]) == 0xFFFF {
			return uintptr(le.Uint16(b[p+2:])), p + 4
		}
		var s []uint16
		for ; le.Uint16(b[p:]) != 0; p += 2 {
			s = append(s, le.Uint16(b[p:]))
		}
		return wstr(syscall.UTF16ToString(s)), p + 2
	}
	n := 0
	for p := 0; p+32 <= len(b); {
		size, head := int(le.Uint32(b[p:])), int(le.Uint32(b[p+4:]))
		if size > 0 { // the first entry is an empty marker
			typ, q := ident(p + 8)
			name, q := ident(q)
			lang := le.Uint16(b[align(q)+6:])
			if ok, _, e := update.Call(h, typ, name, uintptr(lang),
				uintptr(unsafe.Pointer(&b[p+head])), uintptr(size)); ok == 0 {
				die("UpdateResource: %v", e)
			}
			n++
		}
		p = align(p + head + size)
	}
	if ok, _, e := end.Call(h, 0); ok == 0 {
		die("EndUpdateResource: %v", e)
	}
	fmt.Printf("copied %d resources into %s\n", n, target)
}

func main() {
	if len(os.Args) < 3 {
		die("usage: seticon <target.exe> <icon.ico> [group-name]")
	}
	if strings.HasSuffix(strings.ToLower(os.Args[2]), ".res") {
		fromRes(os.Args[1], os.Args[2])
		return
	}
	group := "IDI_ICON1"
	if len(os.Args) > 3 {
		group = os.Args[3]
	}
	ico, err := os.ReadFile(os.Args[2])
	if err != nil {
		die("%v", err)
	}
	r := bytes.NewReader(ico)
	var hdr struct{ Reserved, Type, Count uint16 }
	binary.Read(r, binary.LittleEndian, &hdr)
	if hdr.Type != 1 || hdr.Count == 0 {
		die("not an icon file")
	}
	entries := make([]entry, hdr.Count)
	binary.Read(r, binary.LittleEndian, entries)

	h, _, e := begin.Call(wstr(os.Args[1]), 0)
	if h == 0 {
		die("BeginUpdateResource: %v", e)
	}

	var grp bytes.Buffer
	binary.Write(&grp, binary.LittleEndian, hdr)
	for i, en := range entries {
		id := uint16(i + 1)
		data := ico[en.Offset : en.Offset+en.Size]
		ok, _, e := update.Call(h, rtIcon, uintptr(id), langEnUS,
			uintptr(unsafe.Pointer(&data[0])), uintptr(len(data)))
		if ok == 0 {
			die("UpdateResource icon %d: %v", id, e)
		}
		binary.Write(&grp, binary.LittleEndian, struct {
			W, H, Colors, Reserved uint8
			Planes, BitCount       uint16
			Size                   uint32
			ID                     uint16
		}{en.W, en.H, en.Colors, en.Reserved, en.Planes, en.BitCount, en.Size, id})
	}
	g := grp.Bytes()
	if ok, _, e := update.Call(h, rtGroupIcon, wstr(group), langEnUS,
		uintptr(unsafe.Pointer(&g[0])), uintptr(len(g))); ok == 0 {
		die("UpdateResource group: %v", e)
	}
	if ok, _, e := end.Call(h, 0); ok == 0 {
		die("EndUpdateResource: %v", e)
	}
	fmt.Printf("set %d icon images in %s (group %s)\n", len(entries), os.Args[1], group)
}
