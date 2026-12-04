package acceptance_tests

import (
	"errors"
	"fmt"
	"io"
	"net/http"
	"syscall"

	. "github.com/onsi/ginkgo/v2"
	. "github.com/onsi/gomega"
)

/*
Test strategy:
  - Use an SSH tunnel to make requests to HAProxy that appear to come from 127.0.0.1
  - Requests directly from test runner on Concourse appear to come from 10.0.0.0/8
    We can test whitelisting and blacklisting by using these CIDRs
*/
var _ = Describe("Access Control", func() {
	opsfileWhitelist := `---
# Enable CIDR whitelist
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/cidr_whitelist?
  value: ((cidr_whitelist))
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/block_all?
  value: true
`
	opsfileBlacklist := `---
# Enable CIDR blacklist
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/cidr_blacklist?
  value: ((cidr_blacklist))
`
	opsfileTCPBlocklist := `---
# Enable TCP-layer CIDR blacklist
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/cidr_blocklist_tcp?
  value: ((cidr_blocklist_tcp))
`

	opsfilePlatformDomains := `---
# Restrict platform domains to the trusted CIDRs
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/platform_domains?
  value: ((platform_domains))
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/trusted_domain_cidrs?
  value: 127.0.0.1/32
`

	It("Allows IPs in whitelisted CIDRS", func() {
		haproxyBackendPort := 12000

		// Allow 127.0.0.1/32, but deny other connections
		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    12000,
			haproxyBackendServers: []string{"127.0.0.1"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfileWhitelist}, map[string]interface{}{
			"cidr_whitelist": []string{"127.0.0.1/32"},
		}, true)

		closeLocalServer, localPort := startDefaultTestServer()
		defer closeLocalServer()

		closeBackendTunnel := setupTunnelFromHaproxyToTestServer(haproxyInfo, haproxyBackendPort, localPort)
		defer closeBackendTunnel()

		// Set up a tunnel so that requests to localhost:11000 appear to come from 127.0.0.1
		// on the HAProxy VM as this is now whitelisted
		closeFrontendTunnel := setupTunnelFromLocalMachineToHAProxy(haproxyInfo, 11000, 80)
		defer closeFrontendTunnel()

		By("Denying access from non-whitelisted CIDRs (request from test runner)")
		_, err := http.Get(fmt.Sprintf("http://%s", haproxyInfo.PublicIP))
		Expect(err).To(HaveOccurred())
		Expect(errors.Is(err, io.EOF)).To(BeTrue())

		By("Allowing access to whitelisted CIDRs (request from 127.0.0.1 on HAProxy VM)")
		expectTestServer200(http.Get("http://127.0.0.1:11000"))
	})

	It("Rejects IPs in blacklisted CIDRS", func() {
		haproxyBackendPort := 12000

		// Allow 127.0.0.1/32, but deny other connections
		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    12000,
			haproxyBackendServers: []string{"127.0.0.1"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfileBlacklist}, map[string]interface{}{
			// traffic from test runner appears to come from this CIDR block
			"cidr_blacklist": []string{"10.0.0.0/8"},
		}, true)

		closeLocalServer, localPort := startDefaultTestServer()
		defer closeLocalServer()

		closeBackendTunnel := setupTunnelFromHaproxyToTestServer(haproxyInfo, haproxyBackendPort, localPort)
		defer closeBackendTunnel()

		// Set up a tunnel so that requests to localhost:11000 appear to come from 127.0.0.1
		// on the HAProxy VM as this is now blacklisted
		closeFrontendTunnel := setupTunnelFromLocalMachineToHAProxy(haproxyInfo, 11000, 80)
		defer closeFrontendTunnel()

		By("Denying access from blacklisted CIDRs (request from test runner)")
		_, err := http.Get(fmt.Sprintf("http://%s", haproxyInfo.PublicIP))
		Expect(err).To(HaveOccurred())
		Expect(errors.Is(err, io.EOF)).To(BeTrue())

		By("Allowing access to non-blacklisted CIDRs (request from 127.0.0.1 on HAProxy VM)")
		expectTestServer200(http.Get("http://127.0.0.1:11000"))
	})

	It("Rejects IPs in TCP-layer blocklisted CIDRs", func() {
		haproxyBackendPort := 12000

		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    haproxyBackendPort,
			haproxyBackendServers: []string{"127.0.0.1"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfileTCPBlocklist}, map[string]interface{}{
			// traffic from test runner appears to come from this CIDR block
			"cidr_blocklist_tcp": []string{"10.0.0.0/8"},
		}, true)

		closeLocalServer, localPort := startDefaultTestServer()
		defer closeLocalServer()

		closeBackendTunnel := setupTunnelFromHaproxyToTestServer(haproxyInfo, haproxyBackendPort, localPort)
		defer closeBackendTunnel()

		// Set up a tunnel so that requests to localhost:11000 appear to come from 127.0.0.1
		// on the HAProxy VM, which is NOT in the TCP blocklist
		closeFrontendTunnel := setupTunnelFromLocalMachineToHAProxy(haproxyInfo, 11000, 80)
		defer closeFrontendTunnel()

		By("Denying TCP connections from blocklisted CIDRs (request from test runner)")
		resp, err := http.Get(fmt.Sprintf("http://%s", haproxyInfo.PublicIP))
		if err == nil {
			_, err = io.ReadAll(resp.Body)
			_ = resp.Body.Close()
		}
		Expect(err).To(HaveOccurred())
		Expect(errors.Is(err, syscall.ECONNRESET)).To(BeTrue())

		By("Allowing TCP connections from non-blocklisted CIDRs (request from 127.0.0.1 on HAProxy VM)")
		expectTestServer200(http.Get("http://127.0.0.1:11000"))
	})

	It("Rejects IPs in TCP-layer blocklisted CIDRs when proxy protocol is enabled", func() {
		haproxyBackendPort := 12000

		opsfileTCPBlocklistWithProxyProtocol := opsfileTCPBlocklist + `
# Enable Proxy Protocol
- type: replace
  path: /instance_groups/name=haproxy/jobs/name=haproxy/properties/ha_proxy/accept_proxy?
  value: true
`
		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    haproxyBackendPort,
			haproxyBackendServers: []string{"127.0.0.1"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfileTCPBlocklistWithProxyProtocol}, map[string]interface{}{
			// traffic from test runner appears to come from this CIDR block
			"cidr_blocklist_tcp": []string{"10.1.1.1/32"},
		}, true)

		closeLocalServer, localPort := startDefaultTestServer()
		defer closeLocalServer()

		closeBackendTunnel := setupTunnelFromHaproxyToTestServer(haproxyInfo, haproxyBackendPort, localPort)
		defer closeBackendTunnel()

		By("Denying TCP connections from blocklisted CIDRs via Proxy Protocol header (source IP 10.1.1.1)")
		// Send a request with a Proxy Protocol header advertising a source IP in the blocked 10.0.0.0/8 CIDR.
		// With accept_proxy enabled, HAProxy parses the PROXY header and uses the advertised source IP
		// for the tcp-request session phase ACL evaluation — so this must be rejected.
		err := performProxyProtocolRequestWithSourceIP(haproxyInfo.PublicIP, 80, "/", "10.1.1.1")
		Expect(err).To(HaveOccurred())
		Expect(errors.Is(err, syscall.ECONNRESET)).To(BeTrue())

		By("Allowing TCP connections from non-blocklisted CIDRs via Proxy Protocol header (source IP 192.168.1.1)")
		// Send a request with a Proxy Protocol header advertising a source IP outside the blocked CIDR.
		err = performProxyProtocolRequestWithSourceIP(haproxyInfo.PublicIP, 80, "/", "192.168.1.1")
		Expect(err).NotTo(HaveOccurred())
	})

	It("Restricts platform domains to trusted sources without restricting other hostnames", func() {
		haproxyBackendPort := 12000

		haproxyInfo, _ := deployHAProxy(baseManifestVars{
			haproxyBackendPort:    haproxyBackendPort,
			haproxyBackendServers: []string{"127.0.0.1"},
			deploymentName:        deploymentNameForTestNode(),
		}, []string{opsfilePlatformDomains}, map[string]interface{}{
			"platform_domains": []string{"platform.example.com"},
		}, true)

		closeLocalServer, localPort := startDefaultTestServer()
		defer closeLocalServer()

		closeBackendTunnel := setupTunnelFromHaproxyToTestServer(haproxyInfo, haproxyBackendPort, localPort)
		defer closeBackendTunnel()

		By("Denying untrusted sources access to a platform domain")
		req, err := http.NewRequest("GET", fmt.Sprintf("http://%s", haproxyInfo.PublicIP), nil)
		Expect(err).NotTo(HaveOccurred())
		req.Host = "PLATFORM.EXAMPLE.COM:80"
		resp, err := http.DefaultClient.Do(req)
		Expect(err).NotTo(HaveOccurred())
		defer resp.Body.Close()
		Expect(resp.StatusCode).To(Equal(http.StatusForbidden))

		By("Allowing untrusted sources access to other hostnames")
		req, err = http.NewRequest("GET", fmt.Sprintf("http://%s", haproxyInfo.PublicIP), nil)
		Expect(err).NotTo(HaveOccurred())
		req.Host = "allowed.example.com"
		expectTestServer200(http.DefaultClient.Do(req))

		By("Allowing trusted sources access to a platform domain")
		closeFrontendTunnel := setupTunnelFromLocalMachineToHAProxy(haproxyInfo, 11000, 80)
		defer closeFrontendTunnel()
		req, err = http.NewRequest("GET", "http://127.0.0.1:11000", nil)
		Expect(err).NotTo(HaveOccurred())
		req.Host = "platform.example.com"
		expectTestServer200(http.DefaultClient.Do(req))
	})
})
