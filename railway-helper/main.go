// railway-helper does the two jobs Fider's image has no tool for on Railway.
//
//	railway-helper smtp-log ADDR      an SMTP server that writes each email to stdout, so the
//	                                  deploy logs show sign-in links and codes until a real
//	                                  provider is set (Railway blocks outbound SMTP below Pro)
//	railway-helper notice PORT TEXT   a page that explains a setup problem and answers 200,
//	                                  instead of a crash loop
package main

import (
	"bufio"
	"fmt"
	"html"
	"io"
	"mime"
	"net"
	"net/http"
	"net/mail"
	"os"
	"regexp"
	"strings"
)

func main() {
	switch {
	case len(os.Args) == 3 && os.Args[1] == "smtp-log":
		smtpLog(os.Args[2])
	case len(os.Args) == 4 && os.Args[1] == "notice":
		notice(os.Args[2], os.Args[3])
	default:
		fmt.Fprintln(os.Stderr, "usage: railway-helper smtp-log ADDR | notice PORT TEXT")
		os.Exit(2)
	}
}

func smtpLog(addr string) {
	ln, err := net.Listen("tcp", addr)
	if err != nil {
		fmt.Fprintln(os.Stderr, "railway-mail:", err)
		os.Exit(1)
	}
	for {
		c, err := ln.Accept()
		if err == nil {
			go session(c)
		}
	}
}

func session(c net.Conn) {
	defer c.Close()
	r := bufio.NewReader(c)
	say := func(s string) { fmt.Fprint(c, s+"\r\n") }
	say("220 railway-mail ESMTP")
	for {
		line, err := r.ReadString('\n')
		if err != nil {
			return
		}
		cmd := strings.ToUpper(strings.TrimSpace(line))
		switch {
		case strings.HasPrefix(cmd, "EHLO"):
			say("250-railway-mail")
			say("250 8BITMIME")
		case strings.HasPrefix(cmd, "HELO"):
			say("250 railway-mail")
		case cmd == "DATA":
			say("354 end with .")
			var b strings.Builder
			for {
				l, err := r.ReadString('\n')
				if err != nil {
					return
				}
				if strings.TrimRight(l, "\r\n") == "." {
					break
				}
				b.WriteString(strings.TrimPrefix(l, "."))
			}
			show(b.String())
			say("250 written to the deploy logs")
		case cmd == "QUIT":
			say("221 bye")
			return
		default: // MAIL, RCPT, RSET, NOOP
			say("250 ok")
		}
	}
}

var (
	hrefRe  = regexp.MustCompile(`href=['"]([^'"]+)['"]`)
	tagRe   = regexp.MustCompile(`(?s)<style.*?</style>|<[^>]+>`)
	spaceRe = regexp.MustCompile(`\s+`)
)

func show(raw string) {
	m, err := mail.ReadMessage(strings.NewReader(raw))
	if err != nil {
		fmt.Println("railway-mail: unreadable email:", err)
		return
	}
	body, _ := io.ReadAll(m.Body)
	subject, err := new(mime.WordDecoder).DecodeHeader(m.Header.Get("Subject"))
	if err != nil {
		subject = m.Header.Get("Subject")
	}
	text := strings.TrimSpace(spaceRe.ReplaceAllString(html.UnescapeString(tagRe.ReplaceAllString(string(body), " ")), " "))
	if len(text) > 700 {
		text = text[:700] + "…"
	}
	var links []string
	seen := map[string]bool{}
	for _, h := range hrefRe.FindAllStringSubmatch(string(body), -1) {
		u := html.UnescapeString(h[1])
		if !seen[u] && strings.HasPrefix(u, "http") {
			seen[u] = true
			links = append(links, u)
		}
	}
	fmt.Printf("railway-mail: email to %s: %s\n  %s\n", m.Header.Get("To"), subject, text)
	for _, l := range links {
		fmt.Printf("  link: %s\n", l)
	}
	fmt.Println("railway-mail: (no email provider is set, so this was written here instead of sent)")
}

func notice(port, text string) {
	page := `<!doctype html><meta charset="utf-8"><meta name="viewport" content="width=device-width">
<title>Fider needs one fix</title>
<body style="font:16px/1.5 system-ui,sans-serif;max-width:40rem;margin:4rem auto;padding:0 1rem;color:#222">
<h1 style="font-size:1.4rem">Fider did not start</h1>
<p>` + html.EscapeString(text) + `</p>
<p>Fix it in the Railway dashboard: open the Fider service, then Variables. The service
redeploys after you save, and this page goes away once Fider starts.</p></body>`
	fmt.Fprintln(os.Stderr, "railway: Fider did not start:", text)
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Header().Set("Cache-Control", "no-store")
		io.WriteString(w, page)
	})
	if err := http.ListenAndServe(":"+port, nil); err != nil {
		fmt.Fprintln(os.Stderr, "railway:", err)
		os.Exit(1)
	}
}
