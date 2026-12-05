# THE CANONICAL-INPUT BOUNDARY FOR network-forwarding-model.
#
# FS-172-HDS-020-SDS-010-SMS-010: the consumed-path declaration is only a proof
# if one named place actually reads the canonical input, and that place is the
# subject of the audit. The repository's pipeline lives under `implementation/`,
# which the fleet audit does not scan; this module is the production reader for
# the compiler-emitted site, so the declaration in
# `boundary/consumed-paths.nix` and the reads proven by
# `tests/lib/boundary-manifest.sh` are the same set.
#
# This module is a whitelist, not a default. It copies a field only when the
# input carries it. A field this layer does not declare is not copied, so a
# later stage cannot read an undeclared canonical fact from the input. A missing
# required fact still fails in the stage that owns it; nothing here supplies a
# value (FS-172-HDS-020-SDS-010-SMS-010, FS-172).
{ lib, self ? { outPath = ./.; }, ... }:

let
  # FS-181 Closed-World Policy Authority Set: the compiler's closed authority
  # records, relations, tenants, services and attachments.
  # FS-255 / FS-265: the modeled host-facing interface pair and node roles.
  # FS-260 Default Site Fabric Chain: the staged fabric, transit and uplinks.
  # FS-350 Prefix Subdivision and Reservation Authority: prefix and pool facts.
  # FS-380 / FS-390: IPv4 exit selection and model-owned destination ownership.
  # FS-460 / FS-470: remote egress over the modeled overlays.
  # FS-540: the recursive DNS relationship.
  projectSite =
    site:
    lib.optionalAttrs (site ? addressPools) { addressPools = site.addressPools; }
    // lib.optionalAttrs (site ? attachment) { attachment = site.attachment; }
    // lib.optionalAttrs (site ? attachments) { attachments = site.attachments; }
    // lib.optionalAttrs (site ? communicationContract) {
      communicationContract = site.communicationContract;
    }
    // lib.optionalAttrs (site ? coreNodeNames) { coreNodeNames = site.coreNodeNames; }
    // lib.optionalAttrs (site ? destinationOwnership) {
      destinationOwnership = site.destinationOwnership;
    }
    // lib.optionalAttrs (site ? dns) { dns = site.dns; }
    // lib.optionalAttrs (site ? domains) { domains = site.domains; }
    // lib.optionalAttrs (site ? enterprise) { enterprise = site.enterprise; }
    // lib.optionalAttrs (site ? forwardingSemantics) {
      forwardingSemantics = site.forwardingSemantics;
    }
    // lib.optionalAttrs (site ? hostManagement) { hostManagement = site.hostManagement; }
    // lib.optionalAttrs (site ? hostNatIngress) { hostNatIngress = site.hostNatIngress; }
    // lib.optionalAttrs (site ? links) { links = site.links; }
    // lib.optionalAttrs (site ? localDnsSharingIntent) {
      localDnsSharingIntent = site.localDnsSharingIntent;
    }
    // lib.optionalAttrs (site ? nodes) { nodes = site.nodes; }
    // lib.optionalAttrs (site ? overlayAddressPools) {
      overlayAddressPools = site.overlayAddressPools;
    }
    // lib.optionalAttrs (site ? overlayAttachments) {
      overlayAttachments = site.overlayAttachments;
    }
    // lib.optionalAttrs (site ? ownership) { ownership = site.ownership; }
    // lib.optionalAttrs (site ? policy) { policy = site.policy; }
    // lib.optionalAttrs (site ? policyNodeName) { policyNodeName = site.policyNodeName; }
    // lib.optionalAttrs (site ? pools) { pools = site.pools; }
    // lib.optionalAttrs (site ? prefixAuthority) { prefixAuthority = site.prefixAuthority; }
    // lib.optionalAttrs (site ? recursiveDnsIntent) {
      recursiveDnsIntent = site.recursiveDnsIntent;
    }
    // lib.optionalAttrs (site ? relations) { relations = site.relations; }
    // lib.optionalAttrs (site ? routerLoopbacks) { routerLoopbacks = site.routerLoopbacks; }
    // lib.optionalAttrs (site ? services) { services = site.services; }
    // lib.optionalAttrs (site ? siteId) { siteId = site.siteId; }
    // lib.optionalAttrs (site ? siteName) { siteName = site.siteName; }
    // lib.optionalAttrs (site ? sourceAudit) { sourceAudit = site.sourceAudit; }
    // lib.optionalAttrs (site ? tenants) { tenants = site.tenants; }
    // lib.optionalAttrs (site ? topology) { topology = site.topology; }
    // lib.optionalAttrs (site ? trafficPaths) { trafficPaths = site.trafficPaths; }
    // lib.optionalAttrs (site ? transit) { transit = site.transit; }
    // lib.optionalAttrs (site ? transport) { transport = site.transport; }
    // lib.optionalAttrs (site ? units) { units = site.units; }
    // lib.optionalAttrs (site ? uplinkCoreNames) { uplinkCoreNames = site.uplinkCoreNames; }
    // lib.optionalAttrs (site ? uplinkNames) { uplinkNames = site.uplinkNames; }
    // lib.optionalAttrs (site ? uplinks) { uplinks = site.uplinks; }
    // lib.optionalAttrs (site ? upstreams) { upstreams = site.upstreams; }
    // lib.optionalAttrs (site ? upstreamSelectorNodeName) {
      upstreamSelectorNodeName = site.upstreamSelectorNodeName;
    };

  projectSites = lib.mapAttrs (_: projectSite);

  projectEnterprise =
    enterprise:
    enterprise // { site = projectSites (enterprise.site or { }); };
in
{
  inherit projectSite;

  project =
    input:
    if input ? sites then
      input // { sites = lib.mapAttrs (_: projectSites) input.sites; }
    else if input ? enterprise then
      input // { enterprise = lib.mapAttrs (_: projectEnterprise) input.enterprise; }
    else
      input;
}
