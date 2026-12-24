#pragma once
#include <StageProgram.hpp>
#include <touhou_ctr/StageLayers.hpp>

namespace th08
{
struct StageIndex
{
    TouhouCtr::StageLayers<4> layers;
    std::vector<const StageInstance *> ordered;

    void Prepare(StageProgram &program)
    {
        const auto *instances = program.instances();
        const auto objects = program.objects();
        ordered.resize(program.instances_size());
        layers.Prepare(ordered.data(), program.instances_size(),
                       [&](unsigned i) { return objects[instances[i].object]->layer; },
                       [&](unsigned i) { return instances + i; });
    }

    auto Instances(unsigned layer) const { return layers.Instances(ordered.data(), layer); }
};

inline StageIndex stageIndex;
}
