import sys, struct, os
sys.path.insert(0, os.path.expanduser('~/ios-tulip/tools'))
import adt
src, new_adt, out = sys.argv[1:4]
p = bytearray(open(src, 'rb').read())
magic, ver, nsegs = struct.unpack_from('<8sII', p, 0)
assert magic == b'VINCEXNU' and ver == 1, (magic, ver)
virt_base, entry, adt_off, adt_size, kernel_end, phys_base, mem_size = struct.unpack_from('<7Q', p, 0x10)
segs = [struct.unpack_from('<4Q', p, 0x2a8 + 32 * i) for i in range(nsegs)]
assert max(fo + fs for (_, _, fo, fs) in segs) <= adt_off, 'segments overlap the ADT'
assert not bytes(p[adt_off + adt_size:]).strip(b'\0'), 'data after the ADT, refusing'
new = open(new_adt, 'rb').read()
root, _ = adt.parse(new)
ch = next(c for c in root.children if c.name == 'chosen')
db = struct.unpack('<Q', ch.prop('dram-base'))[0]
ds = struct.unpack('<Q', ch.prop('dram-size'))[0]
assert (db, ds) == (phys_base, mem_size), 'RAM mismatch: %x %x vs %x %x' % (db, ds, phys_base, mem_size)
q = bytearray(p[:adt_off]) + new
q += b'\0' * (-len(q) & 0xf)
struct.pack_into('<Q', q, 0x28, len(new))
open(out, 'wb').write(q)
print('ok: adt_off=%#x old_adt=%d new_adt=%d payload=%d' % (adt_off, adt_size, len(new), len(q)))
