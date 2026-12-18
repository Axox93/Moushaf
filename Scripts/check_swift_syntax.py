"""Optional grammar check. Does not type-check Apple APIs or replace Xcode."""
from pathlib import Path
from tree_sitter import Language,Parser
import tree_sitter_swift
root=Path(__file__).resolve().parents[1]
parser=Parser(Language(tree_sitter_swift.language()))
failed=[];files=sorted(root.rglob('*.swift'))
for path in files:
    tree=parser.parse(path.read_bytes())
    if tree.root_node.has_error:
        failed.append(path)
        def walk(node):
            if node.type=='ERROR' or node.is_missing:print(path.relative_to(root),node.start_point,node.end_point,node.type)
            for child in node.children:walk(child)
        walk(tree.root_node)
print(f'Swift grammar: {len(files)} files, {len(failed)} failures. Xcode compilation not performed.')
raise SystemExit(bool(failed))
