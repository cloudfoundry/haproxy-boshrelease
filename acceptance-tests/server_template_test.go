package acceptance_tests

import (
	"errors"
	"fmt"
	"io"
	"net"
	"net/http"
	"strings"
	"time"

	. "github.com/onsi/ginkgo/v2"
	. "github.com/onsi/gomega"
	"golang.org/x/net/dns/dnsmessage"
)

var _ = Describe("Backend server-template", func() {
	It("discovers and proxies to backends from multiple DNS server templates", func() {
		const backendPort = 12000
		const dnsTunnelPort = 15353
		const opsfileServerTemplate = `---
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/backend_server_template?
  value:
    enabled: true
    count: 2
    templates:
    - prefix: z1-node
      fqdn: z1.acceptance.test
    - prefix: z2-node
      fqdn: z2.acceptance.test
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/resolvers?
  value:
  - acceptance: 127.0.0.2
# The test DNS server only becomes reachable after the deployment, so HAProxy must not resolve at startup
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/backend_config?
  value: default-server init-addr none
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/dns_hold?
  value: 1s
`
		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    backendPort,
			haproxyBackendServers: []string{"127.0.0.4"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfileServerTemplate}, map[string]interface{}{}, true)

		By("Starting a local DNS server and exposing it to HAProxy on 127.0.0.2:53")
		closeDNSServer, dnsPort := startTestDNSServer(map[string][][4]byte{
			"z1.acceptance.test.": {{127, 0, 0, 1}, {127, 0, 0, 2}},
			"z2.acceptance.test.": {{127, 0, 0, 3}},
		})
		DeferCleanup(closeDNSServer)
		DeferCleanup(setupTunnelFromHaproxyToTestServer(haproxyInfo, dnsTunnelPort, dnsPort))

		// socat forwards each UDP query over its own TCP connection through the SSH tunnel
		const pidFile = "/tmp/server-template-dns.pid"
		_, stderr, err := runOnRemote(haproxyInfo.SSHUser, haproxyInfo.PublicIP, haproxyInfo.SSHPrivateKey, fmt.Sprintf(
			"sudo sh -c 'nohup socat -T 5 UDP4-RECVFROM:53,bind=127.0.0.2,reuseaddr,fork TCP4:127.0.0.1:%d </dev/null >/dev/null 2>&1 & echo $! > %s'",
			dnsTunnelPort, pidFile))
		Expect(err).NotTo(HaveOccurred(), stderr)
		DeferCleanup(func() {
			_, stderr, err := runOnRemote(haproxyInfo.SSHUser, haproxyInfo.PublicIP, haproxyInfo.SSHPrivateKey,
				fmt.Sprintf("sudo sh -c 'kill $(cat %[1]s) && rm -f %[1]s'", pidFile))
			Expect(err).NotTo(HaveOccurred(), stderr)
		})

		for _, ip := range []string{"127.0.0.1", "127.0.0.2", "127.0.0.3"} {
			backendIP := ip
			closeServer, localPort := startDefaultTestServer(withHandlerFunc(func(w http.ResponseWriter, r *http.Request) {
				fmt.Fprintln(w, backendIP)
			}))
			DeferCleanup(closeServer)
			DeferCleanup(setupTunnelFromHaproxyIPToTestServerIP(haproxyInfo, backendIP, backendPort, "127.0.0.1", localPort))
		}

		By("Checking that each template creates the configured number of server slots")
		var serverNames []string
		for _, line := range strings.Split(runHAProxySocketCommand(haproxyInfo, "show servers state"), "\n") {
			fields := strings.Fields(line)
			if len(fields) >= 4 && fields[1] == "http-routers-http1" {
				serverNames = append(serverNames, fields[3])
			}
		}
		Expect(serverNames).To(ConsistOf("h1-z1-node1", "h1-z1-node2", "h1-z2-node1", "h1-z2-node2"))

		By("Waiting for DNS discovery and routing requests to every resolved backend")
		client := &http.Client{Timeout: 5 * time.Second}
		defer client.CloseIdleConnections()
		seen := map[string]bool{}
		Eventually(func(g Gomega) {
			resp, err := client.Get(fmt.Sprintf("http://%s", haproxyInfo.PublicIP))
			g.Expect(err).NotTo(HaveOccurred())
			defer resp.Body.Close()
			g.Expect(resp.StatusCode).To(Equal(http.StatusOK))
			body, err := io.ReadAll(resp.Body)
			g.Expect(err).NotTo(HaveOccurred())
			backendIP := strings.TrimSpace(string(body))
			g.Expect(backendIP).To(BeElementOf("127.0.0.1", "127.0.0.2", "127.0.0.3"))
			seen[backendIP] = true
			g.Expect(seen).To(HaveLen(3))
		}, 2*time.Minute, time.Second).Should(Succeed())
	})
})

// startTestDNSServer answers A queries for the given records. Each TCP connection carries exactly
// one unframed DNS message, as forwarded by socat from a UDP datagram.
func startTestDNSServer(records map[string][][4]byte) (func(), int) {
	listener, err := net.Listen("tcp", "127.0.0.1:0")
	Expect(err).NotTo(HaveOccurred())

	go func() {
		for {
			conn, err := listener.Accept()
			if err != nil {
				return
			}
			go func() {
				defer conn.Close()
				if err := serveDNSQuery(conn, records); err != nil {
					writeLog(fmt.Sprintf("Test DNS server failed to answer query: %s", err))
				}
			}()
		}
	}()

	return func() { listener.Close() }, listener.Addr().(*net.TCPAddr).Port
}

func serveDNSQuery(conn net.Conn, records map[string][][4]byte) error {
	if err := conn.SetDeadline(time.Now().Add(5 * time.Second)); err != nil {
		return err
	}

	var request dnsmessage.Message
	var query []byte
	buffer := make([]byte, 4096)
	for {
		n, err := conn.Read(buffer)
		query = append(query, buffer[:n]...)
		if request.Unpack(query) == nil {
			break
		}
		if err != nil {
			if errors.Is(err, io.EOF) {
				return errors.New("incomplete DNS query")
			}
			return err
		}
	}

	answer := buildDNSResponse(request, records)
	response, err := answer.Pack()
	if err != nil {
		return err
	}
	_, err = conn.Write(response)
	return err
}

func buildDNSResponse(request dnsmessage.Message, records map[string][][4]byte) dnsmessage.Message {
	response := dnsmessage.Message{
		Header: dnsmessage.Header{
			ID:            request.ID,
			Response:      true,
			Authoritative: true,
		},
		Questions: request.Questions,
	}
	for _, question := range request.Questions {
		addresses, found := records[strings.ToLower(question.Name.String())]
		if !found {
			response.RCode = dnsmessage.RCodeNameError
			continue
		}
		if question.Type != dnsmessage.TypeA || question.Class != dnsmessage.ClassINET {
			continue
		}
		for _, address := range addresses {
			response.Answers = append(response.Answers, dnsmessage.Resource{
				Header: dnsmessage.ResourceHeader{
					Name:  question.Name,
					Type:  dnsmessage.TypeA,
					Class: dnsmessage.ClassINET,
					TTL:   1,
				},
				Body: &dnsmessage.AResource{A: address},
			})
		}
	}
	return response
}
