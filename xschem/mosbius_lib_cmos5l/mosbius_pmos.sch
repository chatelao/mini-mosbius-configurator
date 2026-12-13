v {xschem version=3.4.8RC file_version=1.2}
G {}
K {}
V {}
S {}
F {}
E {}
N 30 -110 30 -50 {
lab=s}
N -50 -110 30 -110 {
lab=s}
N -50 -20 -10 -20 {
lab=g}
N -50 90 30 90 {
lab=d}
N 30 10 30 90 {
lab=d}
N 150 -200 150 -180 {
lab=well}
N 150 -120 150 -100 {
lab=s}
N 250 -200 250 -180 {
lab=well}
N 250 -120 250 -80 {
lab=b}
N 250 -80 280 -80 {lab=b}
C {sg13cmos5l_pr/sg13_hv_pmos.sym} 10 -20 0 0 {name=M1
l=0.5u
w="wdev"
ng="nfdev"
m=1
mm_ok=1
model=sg13_hv_pmos
spiceprefix=X
}
C {devices/lab_pin.sym} 30 -20 0 0 {name=pb lab=s}
C {devices/iopin.sym} -50 -110 0 1 {name=p7 lab=s}
C {devices/ipin.sym} -50 -20 2 1 {name=p1 lab=g}
C {devices/iopin.sym} -50 90 0 1 {name=p2 lab=d}
C {devices/code.sym} -220 -60 0 0 {name=SIZE only_toplevel=false value=".param wdev='30u*w' nfdev='6*w'"}
C {devices/lab_pin.sym} 250 -80 2 1 {name=pwellrail lab=b}
C {mosbius_implicit_port.sym} 280 -80 1 0 {name=e1}
T {well: split to source/rail by rwell_source/rwell_rail (Chip.bulk_follows_source)} 130 -260 0 0 0.2 0.2 {}
