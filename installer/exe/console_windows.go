//go:build windows

package main

import (
	"syscall"
	"unsafe"
)

// Colours on (Windows 10 and later), and the window's title. Without colours, plain text.
func setupConsole(title string) bool {
	k := syscall.NewLazyDLL("kernel32.dll")
	if t, err := syscall.UTF16PtrFromString(title); err == nil {
		k.NewProc("SetConsoleTitleW").Call(uintptr(unsafe.Pointer(t)))
	}
	h, err := syscall.GetStdHandle(syscall.STD_OUTPUT_HANDLE)
	if err != nil {
		return false
	}
	var mode uint32
	if r, _, _ := k.NewProc("GetConsoleMode").Call(uintptr(h), uintptr(unsafe.Pointer(&mode))); r == 0 {
		return false
	}
	r, _, _ := k.NewProc("SetConsoleMode").Call(uintptr(h), uintptr(mode|0x0004)) // ENABLE_VIRTUAL_TERMINAL_PROCESSING
	return r != 0
}
