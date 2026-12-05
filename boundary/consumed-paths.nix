# THE CONSUMED-PATH DECLARATION FOR network-forwarding-model.
#
# FS-172-HDS-020-SDS-010-SMS-010: every canonical pointer this repository reads is
# declared, and every declared pointer is read. The audit is
# `tests/FS-172-HDS-020-SDS-010-SMS-010-boundary-manifest.sh`.
#
# THE READER IS `lib/boundary/compiler-input.nix`. The pipeline under
# `implementation/` is not the audited source, so it does not read the canonical
# input directly: `implementation/s88/build.nix` projects the input through that
# module first, and the module copies a field only when it is declared here.
#
# AUTHORED FROM THE FS ROWS THIS REPOSITORY IMPLEMENTS, NOT FROM WHAT THE CODE
# READS. A declaration copied out of the source describes the current
# implementation, which is what the audit exists to constrain; adding a path to
# silence the audit is a lie about the boundary (FS-172-HDS-020-SDS-010-SMS-010).
#
# Entries are EXACT dotted pointers. A wildcard, bracket, prefix or bare section
# name is not a declaration and fails as BOUNDARY_CONTRACT_WIDENED.
[
  # FS-181 Closed-World Policy Authority Set.
  { pointer = "site.communicationContract"; fs = "FS-181"; why = "the modeled allow contract and its relations; the closed authority set this layer forwards"; }
  { pointer = "site.relations"; fs = "FS-181"; why = "the compiler-normalized relation records when the contract is not the carrier"; }
  { pointer = "site.services"; fs = "FS-181"; why = "the modeled service records an authority relation may name"; }
  { pointer = "site.tenants"; fs = "FS-181"; why = "the modeled tenant records a relation may name"; }
  { pointer = "site.attachments"; fs = "FS-181"; why = "the modeled tenant/service attachments that place a relation on a node"; }
  { pointer = "site.attachment"; fs = "FS-181"; why = "the singular attachment form accepted for the same modeled relationship"; }
  { pointer = "site.ownership"; fs = "FS-181"; why = "the modeled endpoint and prefix ownership the compiler emits for this site"; }
  { pointer = "site.policy"; fs = "FS-181"; why = "the modeled interface tags and policy facts the contract is evaluated against"; }

  # FS-255 / FS-265 host-facing interface pairs; FS-260 default site chain.
  { pointer = "site.nodes"; fs = "FS-255"; why = "the modeled nodes and their host-facing interfaces"; }
  { pointer = "site.links"; fs = "FS-260"; why = "the modeled fabric links that carry the staged chain"; }
  { pointer = "site.topology"; fs = "FS-260"; why = "the modeled topology the chain and its adjacencies are resolved from"; }
  { pointer = "site.units"; fs = "FS-255"; why = "the modeled unit records used when the node records are not the carrier"; }
  { pointer = "site.coreNodeNames"; fs = "FS-255"; why = "the compiler's explicit core-role hint; a name or prefix never reconstructs it"; }
  { pointer = "site.policyNodeName"; fs = "FS-260"; why = "the compiler's explicit policy-point hint for the staged chain"; }
  { pointer = "site.upstreamSelectorNodeName"; fs = "FS-260"; why = "the compiler's explicit upstream-selector hint for the staged chain"; }
  { pointer = "site.forwardingSemantics"; fs = "FS-260"; why = "the compiler's explicit forwarding-role hints for the staged chain"; }
  { pointer = "site.transit"; fs = "FS-260"; why = "the modeled transit facts the canonical chain is realized as"; }
  { pointer = "site.transport"; fs = "FS-260"; why = "the modeled transport overlays the chain terminates on"; }
  { pointer = "site.uplinks"; fs = "FS-260"; why = "the modeled uplinks a core reaches an exit through"; }
  { pointer = "site.upstreams"; fs = "FS-260"; why = "the modeled upstream cores and exits the chain selects"; }
  { pointer = "site.uplinkNames"; fs = "FS-260"; why = "the compiler-emitted uplink identities the chain preserves"; }
  { pointer = "site.uplinkCoreNames"; fs = "FS-260"; why = "the compiler-emitted core identities that own those uplinks"; }
  { pointer = "site.trafficPaths"; fs = "FS-260"; why = "the compiler-emitted staged traversal the forwarding model must preserve"; }
  { pointer = "site.enterprise"; fs = "FS-260"; why = "the modeled enterprise scope of the site"; }
  { pointer = "site.siteId"; fs = "FS-260"; why = "the modeled site identity the admin scope is emitted under"; }
  { pointer = "site.siteName"; fs = "FS-260"; why = "the modeled site name the stable link and lane identities are built from"; }

  # FS-350 Prefix Subdivision and Reservation Authority.
  { pointer = "site.addressPools"; fs = "FS-350"; why = "the modeled local, p2p and overlay prefix authority"; }
  { pointer = "site.pools"; fs = "FS-350"; why = "the modeled pool form the prefix authority is normalized from"; }
  { pointer = "site.domains"; fs = "FS-350"; why = "the modeled tenant and external prefix domains"; }
  { pointer = "site.routerLoopbacks"; fs = "FS-350"; why = "the modeled per-router loopback assignments"; }
  { pointer = "site.prefixAuthority"; fs = "FS-350"; why = "the modeled prefix reservations, consumer requests and route-import constraints (FS-480) the authority records are classified from"; }

  # FS-380 / FS-390 IPv4 exit selection and destination classification.
  { pointer = "site.hostNatIngress"; fs = "FS-380"; why = "the modeled host NAT ingress selection for the IPv4 exit"; }
  { pointer = "site.hostManagement"; fs = "FS-982"; why = "the explicit compiler host-management atom, never admitted from provenance"; }
  { pointer = "site.destinationOwnership"; fs = "FS-390"; why = "the model-owned public IPv4 destinations, classified before route selection"; }

  # FS-460 / FS-470 remote egress over the modeled overlays.
  { pointer = "site.overlayAttachments"; fs = "FS-460"; why = "the modeled overlay participant attachments"; }
  { pointer = "site.overlayAddressPools"; fs = "FS-470"; why = "the modeled overlay IPAM authority the overlay path consumes"; }

  # FS-173 Layer Boundary Contract: the compiler's per-object source audit is
  # the upstream reference this layer carries, so an emitted forwarding object
  # still resolves to the compiler object and intent object it came from.
  { pointer = "site.sourceAudit"; fs = "FS-173"; why = "the compiler per-object source audit carried into the forwarding model as the emitted objects' upstream reference"; }

  # FS-540 Recursive Domain Name System Relationship Binding.
  { pointer = "site.dns"; fs = "FS-540"; why = "the modeled recursive DNS relationship"; }
  { pointer = "site.recursiveDnsIntent"; fs = "FS-540"; why = "the legacy recursive DNS intent key the input normalizer migrates"; }
  { pointer = "site.localDnsSharingIntent"; fs = "FS-540"; why = "the legacy local DNS sharing intent key the input normalizer migrates"; }
]
