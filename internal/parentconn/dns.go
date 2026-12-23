package parentconn

import (
	"encoding/binary"
	"net"
	"strings"
	"sync"
)

// wildcardDNS is a minimal RFC 1035 UDP DNS responder that answers every A query
// with a single fixed IPv4 address (for captive-portal interception on SoftAP)
// and replies NOERROR with zero answers to AAAA/HTTPS/other query types so phones
// do not stall waiting for IPv6 resolution.
type wildcardDNS struct {
	conn     net.PacketConn
	targetIP [4]byte
	onQuery  func(clientIP, qname string)

	wg        sync.WaitGroup
	closeOnce sync.Once
}

func startWildcardDNS(listenAddr string, targetIP net.IP, onQuery func(clientIP, qname string)) (*wildcardDNS, error) {
	ip4 := targetIP.To4()
	if ip4 == nil {
		return nil, &net.AddrError{Err: "target IP must be IPv4", Addr: targetIP.String()}
	}
	conn, err := net.ListenPacket("udp4", listenAddr)
	if err != nil {
		return nil, err
	}
	d := &wildcardDNS{
		conn:    conn,
		onQuery: onQuery,
	}
	copy(d.targetIP[:], ip4)
	d.wg.Add(1)
	go d.serve()
	return d, nil
}

func (d *wildcardDNS) Addr() net.Addr {
	if d == nil || d.conn == nil {
		return nil
	}
	return d.conn.LocalAddr()
}

func (d *wildcardDNS) Close() {
	if d == nil {
		return
	}
	d.closeOnce.Do(func() {
		_ = d.conn.Close()
		d.wg.Wait()
	})
}

func (d *wildcardDNS) serve() {
	defer d.wg.Done()
	buf := make([]byte, 1500)
	for {
		n, addr, err := d.conn.ReadFrom(buf)
		if err != nil {
			return
		}
		resp, qname, ok := buildDNSResponse(buf[:n], d.targetIP)
		if !ok {
			continue
		}
		if d.onQuery != nil {
			host := addr.String()
			if udpAddr, ok := addr.(*net.UDPAddr); ok && udpAddr.IP != nil {
				host = udpAddr.IP.String()
			}
			d.onQuery(host, qname)
		}
		_, _ = d.conn.WriteTo(resp, addr)
	}
}

// buildDNSResponse parses a single-question DNS query and builds a minimal response.
// Returns (responseBytes, lowercaseQName, true) on valid queries.
func buildDNSResponse(req []byte, targetIP [4]byte) ([]byte, string, bool) {
	if len(req) < 12 {
		return nil, "", false
	}
	flags := binary.BigEndian.Uint16(req[2:4])
	// Ignore DNS responses (QR bit set).
	if flags&0x8000 != 0 {
		return nil, "", false
	}
	qdCount := binary.BigEndian.Uint16(req[4:6])
	if qdCount == 0 {
		return nil, "", false
	}

	// Parse first QNAME starting at byte 12.
	pos := 12
	var labels []string
	for {
		if pos < 0 || pos >= len(req) {
			return nil, "", false
		}
		l := int(req[pos]) //nolint:gosec // bounds checked directly above (0 <= pos < len(req))
		pos++
		if l == 0 {
			break
		}
		// Reject compression pointers in question section.
		if l&0xC0 != 0 || pos+l > len(req) {
			return nil, "", false
		}
		labels = append(labels, strings.ToLower(string(req[pos:pos+l])))
		pos += l
	}
	// Need 4 bytes after QNAME for QTYPE + QCLASS.
	if pos < 12 || pos+4 > len(req) {
		return nil, "", false
	}
	qtype := binary.BigEndian.Uint16(req[pos : pos+2])
	qclass := binary.BigEndian.Uint16(req[pos+2 : pos+4])
	qEnd := pos + 4
	qname := strings.Join(labels, ".")

	// Build response header: QR=1, AA=1, preserve RD, RA=1, RCODE=0.
	resp := make([]byte, 0, qEnd+16)
	resp = append(resp, req[0], req[1]) // Transaction ID
	rd := flags & 0x0100
	respFlags := uint16(0x8480) | rd
	resp = binary.BigEndian.AppendUint16(resp, respFlags)
	resp = binary.BigEndian.AppendUint16(resp, 1) // QDCOUNT = 1

	// Answer Type A (1) or ANY (255) in Class IN (1) with our gateway IPv4.
	answerA := (qtype == 1 || qtype == 255) && (qclass == 1 || qclass == 255)
	if answerA {
		resp = binary.BigEndian.AppendUint16(resp, 1) // ANCOUNT = 1
	} else {
		resp = binary.BigEndian.AppendUint16(resp, 0) // ANCOUNT = 0 (clean NOERROR for AAAA/HTTPS)
	}
	resp = binary.BigEndian.AppendUint16(resp, 0) // NSCOUNT = 0
	resp = binary.BigEndian.AppendUint16(resp, 0) // ARCOUNT = 0

	// Copy original Question section verbatim.
	if qEnd > len(req) {
		return nil, "", false
	}
	resp = append(resp, req[12:qEnd]...) //nolint:gosec // bounds checked above (12 <= pos, qEnd <= len(req))

	if answerA {
		resp = append(resp, 0xC0, 0x0C)               // Pointer to QNAME at offset 12
		resp = binary.BigEndian.AppendUint16(resp, 1) // TYPE = A
		resp = binary.BigEndian.AppendUint16(resp, 1) // CLASS = IN
		resp = binary.BigEndian.AppendUint32(resp, 5) // TTL = 5s (never cache captive redirect)
		resp = binary.BigEndian.AppendUint16(resp, 4) // RDLENGTH = 4
		resp = append(resp, targetIP[0], targetIP[1], targetIP[2], targetIP[3])
	}

	return resp, qname, true
}
