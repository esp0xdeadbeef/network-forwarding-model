{
  lib,
  self ? {
    outPath = ./.;
  },
  ...
}:
{ config }:

let
  attrs = import ./attrs.nix { inherit lib self; };
  inherit (attrs) getAttrPathOr mergeAttrs;

  mkEmptySite = import ./empty-site.nix;
  domainsLib = import ./domains.nix {
    inherit lib getAttrPathOr mergeAttrs;
  };
  shapeLib = import ./shape.nix {
    inherit (attrs) getAttrPathOr hasAttrPath;
  };
  inherit (domainsLib) normalizeDomains normalizePolicy;
  inherit (shapeLib)
    normalizeAddressPools
    normalizeCommunicationContract
    normalizeLinks
    normalizeNodes
    normalizeTopology
    siteAttachmentsFromTopology
    siteCoreNodeNamesFromTopology
    ;

  # FS-171 Layer Ownership Invariants: the forwarding model consumes only
  # compiler-emitted fields. It shall not read meta.provenance.originalInputs
  # (the raw intent copy), which is a foreign source class. The compiler emits
  # every field this layer needs (relations, topology, transport overlays,
  # addressPools, dns); a missing field is an upstream canonical-contract gap,
  # not a license to read raw intent.
  # FS-173-HDS-010-SDS-010-SMS-020: the allowed input class is closed. The
  # forwarding model consumes compiler output (or the normalized enterprise form
  # that IS this layer's output). A raw intent, an inventory tree, or a renderer
  # artifact used to fall through to `{ }` and produce an empty model, which is
  # a silent accept of a foreign class. Name the expected class and the class
  # received instead of emitting nothing.
  inputClass =
    if config ? sites then
      "compiler-output"
    else if config ? enterprise then
      "forwarding-model"
    else if config ? realization then
      "inventory"
    else if config ? renderedHost || config ? renderedNetworks || config ? canonicalSites then
      "renderer-output"
    else
      "intent";

  explicitSitesByEnterprise =
    if config ? sites then
      config.sites
    else if config ? enterprise then
      builtins.mapAttrs (_: enterpriseValue: enterpriseValue.site or { }) config.enterprise
    else
      throw (
        "E_NFM_INPUT_CLASS: /: network-forwarding-model consumes compiler output "
        + "(a value with `sites`); it received class '${inputClass}'. Raw intent, raw "
        + "inventory, and renderer output are rejected inputs (FS-173)."
      );

  allEnterpriseNames = builtins.attrNames explicitSitesByEnterprise;

  mergeSitesForEnterprise =
    enterpriseName:
    let
      explicit = explicitSitesByEnterprise.${enterpriseName} or { };
      siteNames = builtins.attrNames explicit;
    in
    builtins.listToAttrs (
      builtins.map (
        siteId:
        let
          explicitSite = explicit.${siteId} or { };
        in
        {
          name = siteId;
          value = explicitSite;
        }
      ) siteNames
    );

  rawSitesByEnterprise = builtins.listToAttrs (
    builtins.map (enterpriseName: {
      name = enterpriseName;
      value = mergeSitesForEnterprise enterpriseName;
    }) allEnterpriseNames
  );

  normalizeSite =
    enterpriseName: siteId: site:
    let
      raw = site;
      merged = mkEmptySite // raw;
      addressPools = normalizeAddressPools raw;
      topology = normalizeTopology merged;
      nodes = normalizeNodes merged;
      links = normalizeLinks merged;
      communicationContract = normalizeCommunicationContract merged;
      domains = normalizeDomains merged;
      attachments =
        if merged ? attachments && merged.attachments != [ ] then
          merged.attachments
        else
          siteAttachmentsFromTopology merged;
      policy = normalizePolicy {
        site = merged;
        inherit domains attachments;
      };
      coreNodeNames =
        if merged ? coreNodeNames && merged.coreNodeNames != [ ] then
          merged.coreNodeNames
        else
          siteCoreNodeNamesFromTopology merged;

      # FS-540: Preserve address-free DNS intent contracts through the compiler
      # pipeline so the CPM can emit named-dns-binding and local-dns-sharing
      # runtime targets. The original intent keys are recursiveDnsIntent and
      # localDnsSharingIntent; the CPM expects them nested under dns.recursive
      # and dns.localSharing.
      mergedDns = merged.dns or { };
      dns =
        mergedDns
        // (
          if merged ? recursiveDnsIntent || merged ? localDnsSharingIntent then
            { }
            // lib.optionalAttrs (merged ? recursiveDnsIntent) { recursive = merged.recursiveDnsIntent; }
            // lib.optionalAttrs (
              merged ? localDnsSharingIntent && !builtins.isList merged.localDnsSharingIntent
            ) { localSharing = merged.localDnsSharingIntent; }
            // lib.optionalAttrs (
              merged ? localDnsSharingIntent && builtins.isList merged.localDnsSharingIntent
            ) { localSharingRelations = merged.localDnsSharingIntent; }
          else
            { }
        );
    in
    merged
    // {
      enterprise = merged.enterprise or enterpriseName;
      siteId = merged.siteId or siteId;
      addressPools = addressPools;
      attachments = attachments;
      communicationContract = communicationContract;
      policy = policy;
      coreNodeNames = coreNodeNames;
      domains = domains;
      topology = topology;
      hostNatIngress = (merged.topology.hostNatIngress or (merged.hostNatIngress or { }));
      nodes = nodes;
      links = links;
      transport = merged.transport or { };
      transit = (merged.transit or { }) // {
        ordering =
          if merged.transit ? ordering then
            merged.transit.ordering
          else if merged ? transit && builtins.isAttrs merged.transit && merged.transit ? links then
            merged.transit.links
          else
            topology.links;
      };
    }
    // lib.optionalAttrs (dns != { }) { inherit dns; };

  normalizedSitesByEnterprise = builtins.mapAttrs (
    enterpriseName: sites:
    builtins.mapAttrs (siteId: site: normalizeSite enterpriseName siteId site) sites
  ) rawSitesByEnterprise;

in
normalizedSitesByEnterprise
