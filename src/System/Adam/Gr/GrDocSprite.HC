#help_index "Graphics/Sprite;DolDoc/Output;StdOut/DolDoc"

//What a picture in a document may hold. A document can come from anyone, and the window manager draws it: what it
//can't draw in time, all windows wait for. The biggest of the 294 pictures that come with CalicOS: 581 from its
//middle, pen 5, cost 23,000. The picture editor makes pens up to 16, and nothing bigger than the screen.
#define PIC_CO_MAX	0x10000		//Coordinates and radius. No sum or product of them gets out of range
#define PIC_PEN_MAX	63		//GR_PEN_BRUSHES_NUM-1: wider ones are drawn point by point
#define PIC_SIDES_MAX	0x1000		//Of a polygon. More can't be told from a circle
#define PIC_AREA_MAX	0x400000	//More pixels than any screen has: the rest is cut off
#define PIC_COST_MAX	30000000	//Pixels that one drawing touches, about. The slowest ones took 0.15 s in QEMU
#define PIC_DOC_MAX	45000000	//All pictures of a document together. The fullest that comes with CalicOS: 22 million

Bool PicCoOk(I32 *p,I64 n)
{
  I64 i;
  for (i=0;i<n;i++)
    if (!(-PIC_CO_MAX<=p[i]<=PIC_CO_MAX)) return FALSE;
  return TRUE;
}

Bool PicAngleOk(I64 f)
{//f: an F64. Not infinite, not "no number", and not so big that Sin makes nothing of it
  return f>>52&0x7FF<1023+20;
}

I64 PicWay(I32 *p,I64 n,I64 dims,Bool closed)
{//How long is the way through these points, at most?
  I64 i,j,k,res=0;
  for (i=0;i<n;i++) {
    j=i+1;
    if (j==n) {
      if (!closed) return res;
      j=0;
    }
    for (k=0;k<dims;k++) res+=AbsI64(p[i*dims+k]-p[j*dims+k]);
  }
  return res;
}

Bool PicMeshOk(CD3I32 *p,I64 vertex_cnt,CMeshTri *tri,I64 tri_cnt,I64 *_cost)
{//The corners are inside the data already
  I64 i,j,d;
  if (!PicCoOk(p,vertex_cnt*3)) return FALSE;
  for (i=0;i<tri_cnt;i++,tri++) {
    if (tri->color&~(ROPF_TWO_SIDED|ROPF_HALF_RANGE_COLOR|15)) return FALSE;
    for (j=0;j<3;j++)
      if (!(0<=tri->nums[j]<vertex_cnt)) return FALSE;
    d=D3I32Dist(&p[tri->nums[0]],&p[tri->nums[1]])+1;
    d*=D3I32Dist(&p[tri->nums[0]],&p[tri->nums[2]])+1;
    *_cost+=100+MinI64(d,PIC_AREA_MAX);
  }
  return TRUE;
}

public I64 SpriteCheck(U8 *elems,I64 size)
{//Is this a whole picture, all of it inside its size bytes, and one that can be drawn in time? PIC_BAD, or about how
//many pixels one drawing touches. Nothing outside elems is read. For what comes out of a file
  CSprite *tmpg=elems-offset(CSprite.start);
  I64 t,n,k,cost=1,pen=1,pen2=1,x=0,y=0,left=size;
  U8 *st;
  if (!elems) return PIC_BAD;
  while (left>=sprite_elem_base_sizes[SPT_END]) {
    t=tmpg->type&SPG_TYPE_MASK;
    if (t==SPT_END) return cost;
    if (t>=SPT_TYPES_NUM) return PIC_BAD;
    n=sprite_elem_base_sizes[t];
    if (n>left) return PIC_BAD;
    cost+=50;
    switch (t) {
      case SPT_THICK:
	pen=tmpg->t.thick;
	if (!(0<=pen<=PIC_PEN_MAX)) return PIC_BAD;
	pen2=pen*pen+6;
	break;
      case SPT_SHIFT:
	if (!PicCoOk(&tmpg->p.x1,2)) return PIC_BAD;
	x+=tmpg->p.x1;
	y+=tmpg->p.y1;
	if (!(-PIC_CO_MAX<=x<=PIC_CO_MAX) || !(-PIC_CO_MAX<=y<=PIC_CO_MAX)) return PIC_BAD;
	break;
      case SPT_PT:
	if (!PicCoOk(&tmpg->p.x1,2)) return PIC_BAD;
	cost+=pen2*3;
	break;
      case SPT_FLOOD_FILL:
      case SPT_FLOOD_FILL_NOT:
	if (!PicCoOk(&tmpg->p.x1,2)) return PIC_BAD;
	cost+=1000000;
	break;
      case SPT_ROTATED_RECT:
	if (!PicAngleOk(tmpg->ppa.angle(I64))) return PIC_BAD;
      case SPT_RECT:
	if (!PicCoOk(&tmpg->pp.x1,4)) return PIC_BAD;
	cost+=MinI64(AbsI64(tmpg->pp.x2-tmpg->pp.x1)*AbsI64(tmpg->pp.y2-tmpg->pp.y1),PIC_AREA_MAX);
	break;
      case SPT_LINE:
      case SPT_ARROW:
      case SPT_PLANAR_SYMMETRY:
	if (!PicCoOk(&tmpg->pp.x1,4)) return PIC_BAD;
	cost+=PicWay(&tmpg->pp.x1,2,2,FALSE)*(pen+4);
	break;
      case SPT_CIRCLE:
	if (!PicCoOk(&tmpg->pr.x1,3)) return PIC_BAD;
	cost+=7*AbsI64(tmpg->pr.radius)*pen2;
	break;
      case SPT_POLYGON:
	if (tmpg->pwhas.sides>PIC_SIDES_MAX) return PIC_BAD;
	cost+=MaxI64(tmpg->pwhas.sides,0)*(pen2*2+20);	//Each side begins and ends with the whole pen
      case SPT_ELLIPSE:
	if (!PicCoOk(&tmpg->pwha.x1,4) || !PicAngleOk(tmpg->pwha.angle(I64))) return PIC_BAD;
	cost+=7*MaxI64(AbsI64(tmpg->pwha.width),AbsI64(tmpg->pwha.height))*pen2;
	break;
      case SPT_BITMAP:
	if (!PicCoOk(&tmpg->pwhu.x1,4) || tmpg->pwhu.width<0 || tmpg->pwhu.height<0) return PIC_BAD;
	k=((tmpg->pwhu.width+7)&~7)*tmpg->pwhu.height;
	if ((n+=k)>left) return PIC_BAD;
	cost+=k;
	break;
      case SPT_POLYPT:
	k=tmpg->npu.num;
	if (k<0 || (n+=(k*3+7)>>3)>left || !PicCoOk(&tmpg->npu.x,2)) return PIC_BAD;
	cost+=k*pen2*3;
	break;
      case SPT_POLYLINE:
	k=tmpg->nu.num;
	if (k<0 || (n+=k*sizeof(CD2I32))>left || !PicCoOk(&tmpg->nu.u,k*2)) return PIC_BAD;
	cost+=PicWay(&tmpg->nu.u,k,2,FALSE)*(pen+4)+k*20;
	break;
      case SPT_BSPLINE2:
      case SPT_BSPLINE3:
      case SPT_BSPLINE2_CLOSED:
      case SPT_BSPLINE3_CLOSED:
	k=tmpg->nu.num;
	if (k<0 || (n+=k*sizeof(CD3I32))>left || !PicCoOk(&tmpg->nu.u,k*3)) return PIC_BAD;
	cost+=PicWay(&tmpg->nu.u,k,3,TRUE)*pen2*3+k*50;	//It goes over the same places more than once
	break;
      case SPT_MESH:
	k=tmpg->mu.vertex_cnt;
	if (k<0 || tmpg->mu.tri_cnt<0 || (n+=k*sizeof(CD3I32)+tmpg->mu.tri_cnt*sizeof(CMeshTri))>left ||
	      !PicMeshOk(&tmpg->mu.u,k,(&tmpg->mu.u)(U8 *)+k*sizeof(CD3I32),tmpg->mu.tri_cnt,&cost)) return PIC_BAD;
	break;
      case SPT_SHIFTABLE_MESH:
	k=tmpg->pmu.vertex_cnt;
	if (k<0 || tmpg->pmu.tri_cnt<0 || (n+=k*sizeof(CD3I32)+tmpg->pmu.tri_cnt*sizeof(CMeshTri))>left ||
	      !PicCoOk(&tmpg->pmu.x,3) ||
	      !PicMeshOk(&tmpg->pmu.u,k,(&tmpg->pmu.u)(U8 *)+k*sizeof(CD3I32),tmpg->pmu.tri_cnt,&cost)) return PIC_BAD;
	break;
      case SPT_TEXT:
      case SPT_TEXT_BOX:
      case SPT_TEXT_DIAMOND:
	if (!PicCoOk(&tmpg->ps.x1,2)) return PIC_BAD;
	st=&tmpg->ps.st;
	k=0;
	while (n+k<left && st[k]) k++;
	if (n+k>=left) return PIC_BAD;	//It has no end
	n+=k+1;
	cost+=k*FONT_WIDTH*FONT_HEIGHT;
	break;
    }
    if (cost>PIC_COST_MAX) return PIC_BAD;
    tmpg(U8 *)+=n;
    left-=n;
  }
  return PIC_BAD;
}

I64 DocBinPic(CDocBin *b)
{//Looked at once, before it is drawn or edited the first time, wherever it came from: a file, a copy, the clipboard.
//The data stays as it is, so nothing is lost when the document is saved
  if (!b->pic) b->pic=SpriteCheck(b->data,b->size);
  return b->pic;
}

public CDocEntry *DocSprite(CDoc *doc=NULL,U8 *elems,U8 *fmt=NULL)
{//Put a sprite into a document.  You can, optionally, supply a fmt string
//for $LK,"DolDoc",A="FI:::/System/Help/DolDocOverview.DD"$ cmd with a %d for the bin_num.
  I64 size;
  U8 *st;
  Bool unlock;
  CDocEntry *doc_e;
  CDocBin *tmpb;
  if (!doc && !(doc=DocPut)) return NULL;
  unlock=DocLock(doc);
  size=SpriteSize(elems);
  tmpb=CAlloc(sizeof(CDocBin),doc->mem_task);
  tmpb->size=size;
  tmpb->data=MAlloc(size,doc->mem_task);
  MemCpy(tmpb->data,elems,size);
  tmpb->pic=1;	//A program of the system made it
  tmpb->num=doc->cur_bin_num;
  tmpb->use_cnt=1;
  QueIns(tmpb,doc->bin_head.last);
  if (fmt)
    st=MStrPrint(fmt,doc->cur_bin_num++);
  else
    st=MStrPrint("$$SP,\"\",BI=%d$$",doc->cur_bin_num++);
  doc_e=DocPrint(doc,"%s",st);
  Free(st);
  doc_e->bin_data=tmpb;
  if (doc_e && doc_e->de_flags&DOCEF_TAG && doc_e->tag && *doc_e->tag)
    tmpb->tag=StrNew(doc_e->tag,doc->mem_task);
  if (unlock)
    DocUnlock(doc);
  return doc_e;
}

public CDocEntry *Sprite(U8 *elems,U8 *fmt=NULL)
{//Put sprite to the command-line, $LK,"DocPut",A="MN:DocPut"$.
//If you set fmt, then include dollars ("$$SP ...$$") and leave %d for num.
  CDoc *doc;
  if (doc=DocPut)
    return DocSprite(doc,elems,fmt);
  return NULL;
}
;
