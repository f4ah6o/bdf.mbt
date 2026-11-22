// Run only with a fixed public upstream checkout and the harness's temporary
// synthetic certificates, never with application signing credentials.
package main

import (
	"bytes"
	"crypto/x509"
	"encoding/binary"
	"encoding/json"
	"fmt"
	"log"
	"os"
	"time"

	"github.com/shibukawa/bdf"
	"github.com/shibukawa/bdf/sign"
)

func check(err error) {
	if err != nil {
		log.Fatal(err)
	}
}

func read(path string) []byte {
	b, err := os.ReadFile(path)
	check(err)
	return b
}

func open(path string) *sign.Document {
	b := read(path)
	doc, err := sign.Read(bytes.NewReader(b), int64(len(b)))
	check(err)
	return doc
}

func main() {
	if len(os.Args) < 2 {
		log.Fatal("supply synthetic sign/verify mode")
	}
	switch os.Args[1] {
	case "empty":
		if len(os.Args) != 3 {
			log.Fatal("empty NEW_BDF")
		}
		f, err := os.OpenFile(os.Args[2], os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
		check(err)
		// Marshal the real Go manifest type with a nil Parts slice; the
		// higher-level Document writer normally allocates an empty slice.
		manifest, err := json.Marshal(bdf.Manifest{BDF: 1, Opset: 1})
		check(err)
		header := make([]byte, bdf.HeaderSize)
		copy(header, "bdf\x00")
		binary.LittleEndian.PutUint16(header[4:], 1)
		binary.LittleEndian.PutUint64(header[8:], uint64(len(header)))
		binary.LittleEndian.PutUint64(header[16:], uint64(len(manifest)))
		_, err = f.Write(header)
		check(err)
		_, err = f.Write(manifest)
		check(err)
		check(f.Close())
		open(os.Args[2])
	case "sign":
		if len(os.Args) != 7 {
			log.Fatal("sign SYNTHETIC_BDF NEW_BDF SYNTHETIC_KEY SYNTHETIC_CERT CLAIMS_JSON")
		}
		doc := open(os.Args[2])
		key, certs, err := sign.ParsePEM(read(os.Args[4]), read(os.Args[5]))
		check(err)
		var claims map[string]any
		check(json.Unmarshal([]byte(os.Args[6]), &claims))
		der, err := doc.Sign(key, certs, &sign.Options{
			Claims: claims,
			Time:   time.Now().UTC(),
		})
		check(err)
		f, err := os.OpenFile(os.Args[3], os.O_CREATE|os.O_EXCL|os.O_WRONLY, 0600)
		check(err)
		check(doc.WriteSingle(f, der))
		check(f.Close())
	case "verify":
		if len(os.Args) != 4 {
			log.Fatal("verify SYNTHETIC_BDF SYNTHETIC_TRUSTED_CERT")
		}
		doc := open(os.Args[2])
		trust := x509.NewCertPool()
		if !trust.AppendCertsFromPEM(read(os.Args[3])) {
			log.Fatal("not a synthetic certificate")
		}
		results, err := doc.Verify(&sign.VerifyOptions{Roots: trust})
		check(err)
		if len(results) == 0 {
			log.Fatal("unsigned document")
		}
		payloads := make([]*sign.Payload, 0, len(results))
		for i, s := range results {
			if !s.Valid() {
				log.Fatal(fmt.Errorf("signature %d is not valid under the synthetic policy: %v / %v", i, s.Err, s.TrustErr))
			}
			payloads = append(payloads, s.Payload)
		}
		check(json.NewEncoder(os.Stdout).Encode(payloads))
	default:
		log.Fatal("unsupported mode")
	}
}
