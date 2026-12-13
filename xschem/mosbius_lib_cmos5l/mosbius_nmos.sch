v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N 100 -50 100 20 {
lab=s}
N 100 -200 100 -110 {
lab=d}
N 40 -200 100 -200 {lab=d}
N 40 -80 60 -80 {lab=g}
N 40 20 100 20 {lab=s}
N 220 -200 220 -180 {
lab=well}
N 220 -120 220 -100 {
lab=s}
N 320 -200 320 -180 {
lab=well}
N 320 -120 320 -80 {
lab=b}
N 320 -80 350 -80 {lab=b}
C {sg13cmos5l_pr/sg13_hv_nmos.sym} 80 -80 0 0 {name=M1
l=0.5u
w="wdev"
ng="nfdev"
m=1
mm_ok=1
model=sg13_hv_nmos
spiceprefix=X
}
C {devices/lab_pin.sym} 100 -80 0 0 {name=pb lab=b}
C {devices/iopin.sym} 40 20 0 1 {name=p7 lab=s}
C {devices/ipin.sym} 40 -80 2 1 {name=p1 lab=g}
C {devices/iopin.sym} 40 -200 0 1 {name=p2 lab=d}
C {devices/code.sym} -160 -140 0 0 {name=SIZE only_toplevel=false value=".param wdev='10u*w' nfdev='2*w'"}
C {mosbius_implicit_port.sym} 350 -80 1 0 {name=e1}
T {well: split to source/rail by rwell_source/rwell_rail (Chip.bulk_follows_source)} 200 -260 0 0 0.2 0.2 {}
