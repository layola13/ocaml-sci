# Borrowed smart-pointer dereference runtime repair

ptrace found Mesh pointer already corrupt on entry to triangulate: first words contain allocator tombstones, and faces pointer refers to name bytes. Generated call from cli's parts loop used load shared slot +16 as Mesh, but the slot contains Arc<Box<Mesh>>: both Arc payload and inner Box must be traversed. deref_pointer's repeated-deref borrowed-parameter shortcut skipped the smart-pointer layer. Restrict shortcut to nonsmart pointee types; normal Rc/Box traversal handles smart types.

Small nested Arc<Box<Item>> borrowed-parameter/field regression exit42. Bob minimal cube no longer SIGSEGV but exits160 without JSON, requiring subsequent runtime work. No strict proof work, no backend/bob edits. Full suite via CI.
