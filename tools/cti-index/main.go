// cti-index — Fast concurrent workspace symbol & file indexer for cti
package main

import (
	"bufio"
	"encoding/json"
	"flag"
	"fmt"
	"io/fs"
	"os"
	"path/filepath"
	"regexp"
	"runtime"
	"sort"
	"strings"
	"sync"
	"time"
)

type Symbol struct {
	File string `json:"file"`
	Line int    `json:"line"`
	Kind string `json:"kind"`
	Name string `json:"name"`
}

type IndexReport struct {
	Root       string         `json:"root"`
	Files      int            `json:"files"`
	Symbols    int            `json:"symbols"`
	DurationMs float64        `json:"duration_ms"`
	ByLang     map[string]int `json:"by_lang"`
	Matches    []Symbol       `json:"matches,omitempty"`
}

var skipDirs = map[string]bool{
	".git": true, "node_modules": true, "target": true,
	"build": true, "dist": true, ".cache": true, "__pycache__": true,
}

var extLang = map[string]string{
	".c": "C", ".h": "C/C++", ".cpp": "C++", ".hpp": "C++", ".ino": "C++",
	".S": "Assembly", ".s": "Assembly", ".asm": "Assembly",
	".go": "Go", ".rs": "Rust", ".py": "Python", ".rb": "Ruby",
	".pl": "Perl", ".lua": "Lua", ".js": "JS", ".ts": "TS", ".sh": "Shell",
}

var (
	reAsmGlobl = regexp.MustCompile(`^\s*\.globl\s+([A-Za-z_][A-Za-z0-9_]*)`)
	reGoFunc   = regexp.MustCompile(`^\s*func\s+(?:\([^)]+\)\s*)?([A-Za-z_][A-Za-z0-9_]*)\s*\(`)
	reGoType   = regexp.MustCompile(`^\s*type\s+([A-Za-z_][A-Za-z0-9_]*)\s+(struct|interface)\b`)
	rePyDef    = regexp.MustCompile(`^\s*(?:async\s+)?(def|class)\s+([A-Za-z_][A-Za-z0-9_]*)`)
	reRbDef    = regexp.MustCompile(`^\s*(def|class|module)\s+([A-Za-z_][A-Za-z0-9_!?=]*)`)
	rePlSub    = regexp.MustCompile(`^\s*sub\s+([A-Za-z_][A-Za-z0-9_]*)`)
	reLuaFn    = regexp.MustCompile(`^\s*(?:local\s+)?function\s+([A-Za-z_][A-Za-z0-9_.:]*)`)
	reCFunc    = regexp.MustCompile(`^(?:static\s+)?(?:inline\s+)?(?:const\s+)?[A-Za-z_][A-Za-z0-9_*\s]+\b([A-Za-z_][A-Za-z0-9_]*)\s*\([^;]*\)\s*\{`)
	reCStruct  = regexp.MustCompile(`^\s*(?:typedef\s+)?(struct|class|enum)\s+([A-Za-z_][A-Za-z0-9_]*)`)
)

func scanFile(root, path string) []Symbol {
	f, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer f.Close()

	rel, err := filepath.Rel(root, path)
	if err != nil {
		rel = path
	}
	ext := filepath.Ext(path)

	var syms []Symbol
	sc := bufio.NewScanner(f)
	buf := make([]byte, 0, 64*1024)
	sc.Buffer(buf, 1024*1024)

	lineNo := 0
	for sc.Scan() {
		lineNo++
		line := sc.Text()

		switch ext {
		case ".S", ".s", ".asm":
			if m := reAsmGlobl.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, "asm", m[1]})
			}
		case ".go":
			if m := reGoFunc.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, "func", m[1]})
			} else if m := reGoType.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, m[2], m[1]})
			}
		case ".py":
			if m := rePyDef.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, m[1], m[2]})
			}
		case ".rb":
			if m := reRbDef.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, m[1], m[2]})
			}
		case ".pl":
			if m := rePlSub.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, "sub", m[1]})
			}
		case ".lua":
			if m := reLuaFn.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, "func", m[1]})
			}
		case ".c", ".h", ".cpp", ".hpp", ".ino":
			if m := reCStruct.FindStringSubmatch(line); m != nil {
				syms = append(syms, Symbol{rel, lineNo, m[1], m[2]})
			} else if m := reCFunc.FindStringSubmatch(line); m != nil {
				if m[1] != "if" && m[1] != "for" && m[1] != "while" && m[1] != "switch" {
					syms = append(syms, Symbol{rel, lineNo, "func", m[1]})
				}
			}
		}
	}
	return syms
}

func main() {
	rootFlag := flag.String("root", ".", "Workspace root directory")
	queryFlag := flag.String("q", "", "Filter symbols by substring (case-insensitive)")
	limitFlag := flag.Int("limit", 40, "Max matching symbols to print")
	jsonFlag := flag.Bool("json", false, "Output JSON report")
	flag.Parse()

	start := time.Now()
	root, err := filepath.Abs(*rootFlag)
	if err != nil {
		fmt.Fprintf(os.Stderr, "error: %v\n", err)
		os.Exit(1)
	}

	var files []string
	byLang := make(map[string]int)
	_ = filepath.WalkDir(root, func(path string, d fs.DirEntry, err error) error {
		if err != nil {
			return nil
		}
		if d.IsDir() {
			if skipDirs[d.Name()] {
				return filepath.SkipDir
			}
			return nil
		}
		if lang, ok := extLang[filepath.Ext(path)]; ok {
			files = append(files, path)
			byLang[lang]++
		}
		return nil
	})

	workers := runtime.NumCPU()
	if workers < 2 {
		workers = 2
	}

	jobs := make(chan string, len(files))
	results := make(chan []Symbol, len(files))
	var wg sync.WaitGroup
	for i := 0; i < workers; i++ {
		wg.Add(1)
		go func() {
			defer wg.Done()
			for p := range jobs {
				results <- scanFile(root, p)
			}
		}()
	}
	for _, f := range files {
		jobs <- f
	}
	close(jobs)
	wg.Wait()
	close(results)

	var all []Symbol
	for batch := range results {
		all = append(all, batch...)
	}

	sort.Slice(all, func(i, j int) bool {
		if all[i].File != all[j].File {
			return all[i].File < all[j].File
		}
		return all[i].Line < all[j].Line
	})

	q := strings.ToLower(strings.TrimSpace(*queryFlag))
	var matches []Symbol
	if q != "" {
		for _, s := range all {
			if strings.Contains(strings.ToLower(s.Name), q) || strings.Contains(strings.ToLower(s.File), q) {
				matches = append(matches, s)
			}
		}
	}

	elapsedMs := float64(time.Since(start).Microseconds()) / 1000.0
	report := IndexReport{
		Root:       root,
		Files:      len(files),
		Symbols:    len(all),
		DurationMs: elapsedMs,
		ByLang:     byLang,
		Matches:    matches,
	}

	if *jsonFlag {
		enc := json.NewEncoder(os.Stdout)
		enc.SetIndent("", "  ")
		_ = enc.Encode(report)
		return
	}

	fmt.Printf("\033[1;36m==> cti-index (%s)\033[0m\n", root)
	fmt.Printf("  Indexed %d files, %d symbols in %.2f ms (%d workers)\n",
		report.Files, report.Symbols, report.DurationMs, workers)

	if q != "" {
		fmt.Printf("  Matches for %q: %d\n", *queryFlag, len(matches))
		shown := len(matches)
		if *limitFlag > 0 && shown > *limitFlag {
			shown = *limitFlag
		}
		for i := 0; i < shown; i++ {
			s := matches[i]
			fmt.Printf("    %-28s %-7s %s:%d\n", s.Name, "["+s.Kind+"]", s.File, s.Line)
		}
	}
}
