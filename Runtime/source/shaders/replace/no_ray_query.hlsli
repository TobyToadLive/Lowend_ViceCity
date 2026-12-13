// For a card without DXR: every ray query in a replacement meets nothing. Compiled in place of
// RayQuery by the `.nort` build of the replacements that trace (apps/vicecity/build.rs): such a card
// refuses any program that declares ray tracing, and what a refused pass writes stays black.
#ifndef VICECITY_NO_RAY_QUERY_HLSLI
#define VICECITY_NO_RAY_QUERY_HLSLI

template<uint FLAGS>
struct ViceCityNoRayQuery
{
    uint unused;

    void TraceRayInline(RaytracingAccelerationStructure scene, uint flags, uint mask, RayDesc ray) {}
    bool Proceed() { return false; }
    void Abort() {}
    void CommitNonOpaqueTriangleHit() {}

    uint CommittedStatus() { return 0; } // COMMITTED_NOTHING
    uint CandidateType() { return 0; }

    float CommittedRayT() { return 0.0; }
    uint CommittedPrimitiveIndex() { return 0; }
    uint CommittedGeometryIndex() { return 0; }
    uint CommittedInstanceIndex() { return 0; }
    uint CommittedInstanceID() { return 0; }
    uint CommittedInstanceContributionToHitGroupIndex() { return 0; }
    float2 CommittedTriangleBarycentrics() { return float2(0.0, 0.0); }
    bool CommittedTriangleFrontFace() { return false; }
    float3x4 CommittedObjectToWorld3x4() { return (float3x4)0; }

    float CandidateTriangleRayT() { return 0.0; }
    uint CandidatePrimitiveIndex() { return 0; }
    uint CandidateGeometryIndex() { return 0; }
    uint CandidateInstanceID() { return 0; }
    uint CandidateInstanceContributionToHitGroupIndex() { return 0; }
    float2 CandidateTriangleBarycentrics() { return float2(0.0, 0.0); }
    bool CandidateTriangleFrontFace() { return false; }
};

#define RayQuery ViceCityNoRayQuery

#endif
