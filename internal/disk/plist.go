package disk

import (
	"bytes"
	"encoding/base64"
	"encoding/xml"
	"errors"
	"fmt"
	"io"
	"strconv"
	"strings"
)

type plistDict map[string]any

func parsePlistXML(data []byte) (plistDict, error) {
	dec := xml.NewDecoder(bytes.NewReader(data))
	for {
		tok, err := dec.Token()
		if err != nil {
			if errors.Is(err, io.EOF) {
				return nil, fmt.Errorf("empty plist document")
			}
			return nil, fmt.Errorf("decode plist XML: %w", err)
		}
		start, ok := tok.(xml.StartElement)
		if !ok {
			continue
		}
		if start.Name.Local != "plist" {
			return nil, fmt.Errorf("unexpected root XML element <%s>, want <plist>", start.Name.Local)
		}
		val, err := decodePlistContainerFirstValue(dec)
		if err != nil {
			return nil, err
		}
		dict, ok := val.(plistDict)
		if !ok {
			return nil, fmt.Errorf("expected root plist <dict>, got %T", val)
		}
		return dict, nil
	}
}

func decodePlistContainerFirstValue(dec *xml.Decoder) (any, error) {
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, fmt.Errorf("read plist root value: %w", err)
		}
		switch t := tok.(type) {
		case xml.StartElement:
			return decodePlistValue(dec, t)
		case xml.EndElement:
			return nil, fmt.Errorf("empty <plist> element")
		}
	}
}

func decodePlistValue(dec *xml.Decoder, start xml.StartElement) (any, error) {
	switch start.Name.Local {
	case "dict":
		return decodePlistDict(dec)
	case "array":
		return decodePlistArray(dec)
	case "string", "date":
		return decodeElementText(dec, start.Name.Local)
	case "integer":
		raw, err := decodeElementText(dec, "integer")
		if err != nil {
			return nil, err
		}
		v, err := strconv.ParseInt(strings.TrimSpace(raw), 10, 64)
		if err != nil {
			return nil, fmt.Errorf("parse plist integer %q: %w", raw, err)
		}
		return v, nil
	case "real":
		raw, err := decodeElementText(dec, "real")
		if err != nil {
			return nil, err
		}
		v, err := strconv.ParseFloat(strings.TrimSpace(raw), 64)
		if err != nil {
			return nil, fmt.Errorf("parse plist real %q: %w", raw, err)
		}
		return v, nil
	case "true":
		if err := dec.Skip(); err != nil {
			return nil, err
		}
		return true, nil
	case "false":
		if err := dec.Skip(); err != nil {
			return nil, err
		}
		return false, nil
	case "data":
		raw, err := decodeElementText(dec, "data")
		if err != nil {
			return nil, err
		}
		cleaned := strings.Join(strings.Fields(raw), "")
		b, err := base64.StdEncoding.DecodeString(cleaned)
		if err != nil {
			return nil, fmt.Errorf("decode plist base64 data: %w", err)
		}
		return b, nil
	default:
		if err := dec.Skip(); err != nil {
			return nil, err
		}
		return nil, fmt.Errorf("unsupported plist element <%s>", start.Name.Local)
	}
}

func decodePlistDict(dec *xml.Decoder) (plistDict, error) {
	out := make(plistDict)
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, fmt.Errorf("read plist <dict>: %w", err)
		}
		switch t := tok.(type) {
		case xml.EndElement:
			if t.Name.Local == "dict" {
				return out, nil
			}
			return nil, fmt.Errorf("unexpected end element </%s> inside <dict>", t.Name.Local)
		case xml.StartElement:
			if t.Name.Local != "key" {
				return nil, fmt.Errorf("expected <key> inside <dict>, got <%s>", t.Name.Local)
			}
			key, err := decodeElementText(dec, "key")
			if err != nil {
				return nil, err
			}
			val, err := decodeNextValueInDict(dec, key)
			if err != nil {
				return nil, err
			}
			out[key] = val
		}
	}
}

func decodeNextValueInDict(dec *xml.Decoder, key string) (any, error) {
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, fmt.Errorf("read value for plist key %q: %w", key, err)
		}
		switch t := tok.(type) {
		case xml.StartElement:
			return decodePlistValue(dec, t)
		case xml.EndElement:
			return nil, fmt.Errorf("missing value for plist key %q before </%s>", key, t.Name.Local)
		}
	}
}

func decodePlistArray(dec *xml.Decoder) ([]any, error) {
	var out []any
	for {
		tok, err := dec.Token()
		if err != nil {
			return nil, fmt.Errorf("read plist <array>: %w", err)
		}
		switch t := tok.(type) {
		case xml.EndElement:
			if t.Name.Local == "array" {
				return out, nil
			}
			return nil, fmt.Errorf("unexpected end element </%s> inside <array>", t.Name.Local)
		case xml.StartElement:
			val, err := decodePlistValue(dec, t)
			if err != nil {
				return nil, err
			}
			out = append(out, val)
		}
	}
}

func decodeElementText(dec *xml.Decoder, name string) (string, error) {
	var b strings.Builder
	for {
		tok, err := dec.Token()
		if err != nil {
			return "", fmt.Errorf("read <%s> text: %w", name, err)
		}
		switch t := tok.(type) {
		case xml.CharData:
			b.Write(t)
		case xml.EndElement:
			if t.Name.Local == name {
				return b.String(), nil
			}
			return "", fmt.Errorf("unexpected end element </%s> inside <%s>", t.Name.Local, name)
		case xml.StartElement:
			return "", fmt.Errorf("unexpected nested element <%s> inside <%s>", t.Name.Local, name)
		}
	}
}

func (d plistDict) str(key string) string {
	v, _ := d[key].(string)
	return v
}

func (d plistDict) boolVal(key string) bool {
	v, _ := d[key].(bool)
	return v
}

func (d plistDict) int64Val(key string) int64 {
	v, _ := d[key].(int64)
	return v
}

func (d plistDict) strings(key string) []string {
	raw, ok := d[key].([]any)
	if !ok {
		return nil
	}
	out := make([]string, 0, len(raw))
	for _, item := range raw {
		if s, ok := item.(string); ok {
			out = append(out, s)
		}
	}
	return out
}

func (d plistDict) dicts(key string) []plistDict {
	raw, ok := d[key].([]any)
	if !ok {
		return nil
	}
	out := make([]plistDict, 0, len(raw))
	for _, item := range raw {
		if sub, ok := item.(plistDict); ok {
			out = append(out, sub)
		}
	}
	return out
}
