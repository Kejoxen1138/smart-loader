"""Host model of the NextBASIC menu map and page cache (not a BASIC interpreter)."""
import unittest

def record(marker=' ',label='ROM data'):
    return ('00001 '+marker+' '+label).ljust(32)
def maps(records):
    # Mirrors BASIC: one map of two-byte physical block ids, programs
    # fill from the front, unconditional STOPs fill from the back.
    n=len(records); m=bytearray(2*n); p=s=0
    for block,r in enumerate(records,1):
        if r[6]=='P':
            p+=1; slot=p
        elif r[6]=='S' and r[9]=='T':
            s+=1; slot=n-s+1
        else:
            continue
        m[2*(slot-1):2*slot]=block.to_bytes(2,'big')
    return m,p,s
def get(m,slot): return int.from_bytes(m[2*(slot-1):2*slot],'big')
def automatic_end(m,s,sel):
    total=len(m)//2; lo=1; hi=s; finish=0
    while lo<=hi:
        mid=(lo+hi)//2; b=get(m,total-mid+1)
        if b>=sel: finish=b; hi=mid-1
        else: lo=mid+1
    return finish
def preceding_program(m,p,sel):
    lo=1; hi=p; pos=1
    while lo<=hi:
        slot=(lo+hi)//2; b=get(m,slot)
        if b<=sel: pos=slot; lo=slot+1
        else: hi=slot-1
    return pos
def next_program(m,p,sel):
    lo=1; hi=p; candidate=0
    while lo<=hi:
        slot=(lo+hi)//2; b=get(m,slot)
        if b>sel: candidate=b; hi=slot-1
        else: lo=slot+1
    return candidate
def page(pos): return pos-(pos-1)%15

class MenuModel(unittest.TestCase):
    def crash_layout(self):
        # Based on the observed start and stop positions on this cover tape.
        rows=[record() for _ in range(51)]
        rows[1]=record('P','BASIC LIGHTFORCE')
        rows[33]=record('S','STOP TAPE')
        rows[34]=record('P','BASIC HYPA RAID')
        rows[44]=record('S','STOP TAPE')
        return maps(rows)
    def test_crash_programs_and_auto_end(self):
        m,p,s=self.crash_layout()
        self.assertEqual([get(m,i) for i in range(1,p+1)],[2,35])
        self.assertEqual(automatic_end(m,s,2),34)
        self.assertEqual(automatic_end(m,s,35),45)
        self.assertEqual(automatic_end(m,s,46),0)
    def test_manual_mode_mapping(self):
        m,p,s=self.crash_layout()
        self.assertEqual(preceding_program(m,p,44),2)
        self.assertEqual(preceding_program(m,p,2),1)
        self.assertEqual(preceding_program(m,p,1),1)
        self.assertEqual(next_program(m,p,33),35)
        self.assertEqual(next_program(m,p,35),0)
    def test_conditional_stop_not_auto_cut(self):
        m,p,s=maps([record('P','BASIC LOADER'),record('S','Stop in 48K'),record('S','STOP TAPE')])
        self.assertEqual(automatic_end(m,s,1),3)
    def test_no_stop_uses_end_of_tape(self):
        m,p,s=maps([record('P','BASIC LOADER'),record()])
        self.assertEqual(automatic_end(m,s,1),0)
    def test_map_large_block_numbers(self):
        rows=[record()]*9999
        rows[9997]=record('P','BASIC LAST')
        rows[9998]=record('S','STOP TAPE')
        m,p,s=maps(rows)
        self.assertEqual(get(m,1),9998)
        self.assertEqual(automatic_end(m,s,9998),9999)
    def test_page_cache(self):
        self.assertEqual(page(1),page(15))
        self.assertNotEqual(page(15),page(16))
        self.assertEqual(page(17),page(30))

if __name__=='__main__': unittest.main(verbosity=2)
