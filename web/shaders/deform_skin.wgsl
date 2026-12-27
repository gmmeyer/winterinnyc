fn deform(i: VIn, inst: Inst, time: f32, before: bool) -> Local { return skinned(i, inst, before, i.p, i.n.xyz); }
