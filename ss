import React, { useState, useRef, useEffect } from 'react';
import { 
  Pencil, 
  Eraser, 
  MousePointer2, 
  Download, 
  Trash2, 
  RefreshCcw, 
  Plus, 
  Undo,
  Sparkles,
  Eye,
  Volume2,
  X
} from 'lucide-react';

// --- Utils for Audio ---
const base64ToArrayBuffer = (base64) => {
  const binaryString = window.atob(base64);
  const len = binaryString.length;
  const bytes = new Uint8Array(len);
  for (let i = 0; i < len; i++) {
    bytes[i] = binaryString.charCodeAt(i);
  }
  return bytes.buffer;
};

const pcmToWavBlobUrl = (pcmData, sampleRate = 24000) => {
  const numChannels = 1;
  const bitsPerSample = 16;
  const byteRate = (sampleRate * numChannels * bitsPerSample) / 8;
  const blockAlign = (numChannels * bitsPerSample) / 8;
  const dataSize = pcmData.byteLength;
  const headerSize = 44;
  const totalSize = headerSize + dataSize;

  const buffer = new ArrayBuffer(totalSize);
  const view = new DataView(buffer);

  writeString(view, 0, 'RIFF');
  view.setUint32(4, 36 + dataSize, true);
  writeString(view, 8, 'WAVE');
  writeString(view, 12, 'fmt ');
  view.setUint32(16, 16, true); 
  view.setUint16(20, 1, true); 
  view.setUint16(22, numChannels, true); 
  view.setUint32(24, sampleRate, true); 
  view.setUint32(28, byteRate, true); 
  view.setUint16(32, blockAlign, true); 
  view.setUint16(34, bitsPerSample, true); 
  writeString(view, 36, 'data');
  view.setUint32(40, dataSize, true);

  const pcmBytes = new Uint8Array(pcmData);
  const wavBytes = new Uint8Array(buffer, 44);
  wavBytes.set(pcmBytes);

  const blob = new Blob([buffer], { type: 'audio/wav' });
  return URL.createObjectURL(blob);
};

const writeString = (view, offset, string) => {
  for (let i = 0; i < string.length; i++) {
    view.setUint8(offset + i, string.charCodeAt(i));
  }
};

// --- Flower Component (Defined outside to prevent re-render issues) ---
const Flower = ({ color, x, y, id, mode, onPointerDown }) => (
  <div
    onPointerDown={(e) => onPointerDown(e, id)}
    style={{
      transform: `translate(${x}px, ${y}px)`,
      touchAction: 'none',
    }}
    className={`absolute w-14 h-14 flex items-center justify-center transition-transform ${
      mode === 'cursor' 
        ? 'cursor-grab active:cursor-grabbing hover:scale-105' 
        : mode === 'eraser' 
          ? 'cursor-crosshair hover:scale-90 hover:opacity-50' 
          : 'pointer-events-none opacity-90'
    }`}
  >
    <svg viewBox="0 0 100 100" className="w-full h-full drop-shadow-md pointer-events-none">
      <path
        d="M50 25 C50 10 35 10 35 25 C20 25 20 40 35 40 C20 40 20 55 35 55 C35 70 50 70 50 55 C50 70 65 70 65 55 C80 55 80 40 65 40 C80 40 80 25 65 25 C65 10 50 10 50 25 Z"
        fill={color === 'red' ? '#ef4444' : '#3b82f6'}
        stroke="white"
        strokeWidth="3"
      />
      <circle cx="50" cy="40" r="10" fill="#fbbf24" />
    </svg>
    {mode === 'eraser' && (
      <div className="absolute inset-0 bg-white/30 rounded-full animate-pulse pointer-events-none"></div>
    )}
  </div>
);

const MathFlowerCounters = () => {
  // --- Constants ---
  const apiKey = ""; // System will inject key at runtime

  // --- State ---
  const [items, setItems] = useState([]);
  const [mode, setMode] = useState('cursor'); 
  const [penColor, setPenColor] = useState('#333333');
  const [penSize, setPenSize] = useState(4);
  const [lines, setLines] = useState([]);
  const [currentLine, setCurrentLine] = useState(null);
  const [isDragging, setIsDragging] = useState(false);
  const [dragId, setDragId] = useState(null);
  const [dragOffset, setDragOffset] = useState({ x: 0, y: 0 });
  
  // AI State
  const [aiMessage, setAiMessage] = useState(null);
  const [isAiLoading, setIsAiLoading] = useState(false);
  const [audioUrl, setAudioUrl] = useState(null);

  // Refs
  const stageRef = useRef(null);
  const canvasRef = useRef(null);
  const audioRef = useRef(null);
  
  // Load html2canvas
  useEffect(() => {
    const script = document.createElement('script');
    script.src = "https://html2canvas.hertzen.com/dist/html2canvas.min.js";
    script.async = true;
    document.body.appendChild(script);
    return () => {
      document.body.removeChild(script);
    };
  }, []);

  // --- API Functions ---
  const speakText = async (text) => {
    try {
      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-tts:generateContent?key=${apiKey}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{ parts: [{ text: text }] }],
            generationConfig: {
              responseModalities: ["AUDIO"],
              speechConfig: {
                voiceConfig: {
                  prebuiltVoiceConfig: { voiceName: "Aoede" }
                }
              }
            }
          })
        }
      );

      const data = await response.json();
      if (data.candidates?.[0]?.content?.parts?.[0]?.inlineData) {
        const base64Audio = data.candidates[0].content.parts[0].inlineData.data;
        const pcmData = base64ToArrayBuffer(base64Audio);
        const wavUrl = pcmToWavBlobUrl(pcmData, 24000);
        setAudioUrl(wavUrl);
        setTimeout(() => {
            if(audioRef.current) audioRef.current.play();
        }, 100);
      }
    } catch (error) {
      console.error("TTS Error:", error);
    }
  };

  const generateProblem = async () => {
    setIsAiLoading(true);
    setAiMessage("正在想題目...");
    setAudioUrl(null);
    
    try {
      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-09-2025:generateContent?key=${apiKey}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{
              parts: [{
                text: "請用繁體中文出一個適合小學一年級的數學加減法應用題，主角是紅色花片和藍色花片，數字總和在 10 以內。請用親切的語氣，只要題目就好，不要給我答案。字數控制在 30 字以內。"
              }]
            }]
          })
        }
      );
      
      const data = await response.json();
      const text = data.candidates?.[0]?.content?.parts?.[0]?.text;
      
      if (text) {
        setAiMessage(text);
        speakText(text);
      } else {
        setAiMessage("抱歉，我現在想不到題目。");
      }
    } catch (e) {
      setAiMessage("發生錯誤，請稍後再試。");
    } finally {
      setIsAiLoading(false);
    }
  };

  const analyzeBoard = async () => {
    setIsAiLoading(true);
    setAiMessage("正在算花片...");
    setAudioUrl(null);

    const redCount = items.filter(i => i.color === 'red').length;
    const blueCount = items.filter(i => i.color === 'blue').length;

    try {
      const response = await fetch(
        `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash-preview-09-2025:generateContent?key=${apiKey}`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({
            contents: [{
              parts: [{
                text: `目前白板上有 ${redCount} 個紅色花片和 ${blueCount} 個藍色花片。請用繁體中文，像幼兒園或小學老師一樣親切地告訴學生總共有多少，並給予一句鼓勵的話。例如：「哇！你有3個紅花片...總共是...」`
              }]
            }]
          })
        }
      );
      
      const data = await response.json();
      const text = data.candidates?.[0]?.content?.parts?.[0]?.text;
      
      if (text) {
        setAiMessage(text);
        speakText(text);
      }
    } catch (e) {
      setAiMessage("發生錯誤，請稍後再試。");
    } finally {
      setIsAiLoading(false);
    }
  };

  // --- Flower Logic ---
  const addFlowers = (color, count) => {
    const newItems = [];
    for (let i = 0; i < count; i++) {
      newItems.push({
        id: Date.now() + i,
        color: color,
        x: 50 + (Math.random() * 100) + (i * 20),
        y: 150 + (Math.random() * 100),
      });
    }
    setItems(prev => [...prev, ...newItems]);
  };

  const removeFlower = (id) => {
    setItems(prev => prev.filter(item => item.id !== id));
  };

  const clearItems = () => setItems([]);

  // --- Drag & Erase Logic ---
  const handlePointerDownItem = (e, id) => {
    // Check if in Eraser mode
    if (mode === 'eraser') {
      e.stopPropagation();
      removeFlower(id);
      return;
    }

    if (mode !== 'cursor') return;
    e.stopPropagation();
    const item = items.find(i => i.id === id);
    if (!item) return;

    // FIX: Use currentTarget to get the main container's rect, not inner elements
    const rect = e.currentTarget.getBoundingClientRect();
    const offsetX = e.clientX - rect.left;
    const offsetY = e.clientY - rect.top;

    setDragId(id);
    setDragOffset({ x: offsetX, y: offsetY });
    setIsDragging(true);
  };

  const handlePointerMove = (e) => {
    if (isDragging && mode === 'cursor' && dragId) {
      const stageRect = stageRef.current.getBoundingClientRect();
      let newX = e.clientX - stageRect.left - dragOffset.x;
      let newY = e.clientY - stageRect.top - dragOffset.y;

      newX = Math.max(0, Math.min(newX, stageRect.width - 60));
      newY = Math.max(0, Math.min(newY, stageRect.height - 60));

      setItems(prev => prev.map(item => 
        item.id === dragId ? { ...item, x: newX, y: newY } : item
      ));
    }

    if ((mode === 'pen' || mode === 'eraser') && currentLine) {
      const stageRect = stageRef.current.getBoundingClientRect();
      const x = e.clientX - stageRect.left;
      const y = e.clientY - stageRect.top;
      
      setCurrentLine(prev => ({
        ...prev,
        points: [...prev.points, { x, y }]
      }));
    }
  };

  const handlePointerUp = () => {
    if (isDragging) {
      setIsDragging(false);
      setDragId(null);
    }
    if (currentLine) {
      setLines(prev => [...prev, currentLine]);
      setCurrentLine(null);
    }
  };

  // --- Drawing Logic ---
  const handleStagePointerDown = (e) => {
    if (mode === 'cursor') return;
    
    const stageRect = stageRef.current.getBoundingClientRect();
    const x = e.clientX - stageRect.left;
    const y = e.clientY - stageRect.top;

    setCurrentLine({
      tool: mode,
      color: mode === 'eraser' ? '#ffffff' : penColor,
      size: mode === 'eraser' ? 30 : penSize,
      points: [{ x, y }]
    });
  };

  useEffect(() => {
    const canvas = canvasRef.current;
    if (!canvas) return;
    
    const parent = canvas.parentElement;
    if (parent) {
      canvas.width = parent.clientWidth;
      canvas.height = parent.clientHeight;
    }

    const ctx = canvas.getContext('2d');
    ctx.lineCap = 'round';
    ctx.lineJoin = 'round';
    ctx.clearRect(0, 0, canvas.width, canvas.height);

    [...lines, currentLine].forEach(line => {
      if (!line) return;
      ctx.beginPath();
      ctx.lineWidth = line.size;
      ctx.strokeStyle = line.tool === 'eraser' ? 'rgba(255,255,255,1)' : line.color;
      
      if (line.tool === 'eraser') {
         ctx.globalCompositeOperation = 'destination-out';
      } else {
         ctx.globalCompositeOperation = 'source-over';
      }

      if (line.points.length > 0) {
        ctx.moveTo(line.points[0].x, line.points[0].y);
        line.points.forEach(p => ctx.lineTo(p.x, p.y));
      }
      ctx.stroke();
    });
  }, [lines, currentLine, items]);

  const undoLastLine = () => {
    setLines(prev => prev.slice(0, -1));
  };

  const clearCanvas = () => {
    setLines([]);
  };

  const handleScreenshot = () => {
    if (!stageRef.current || !window.html2canvas) {
      alert("截圖功能正在載入中，請稍後再試！");
      return;
    }
    window.html2canvas(stageRef.current, {
      scale: 2,
      backgroundColor: '#ffffff',
      useCORS: true
    }).then(canvas => {
      const link = document.createElement('a');
      link.download = `數學花片練習-${new Date().toLocaleTimeString()}.png`;
      link.href = canvas.toDataURL();
      link.click();
    });
  };

  return (
    <div className="flex flex-col h-screen bg-amber-50 font-sans select-none overflow-hidden"
         onPointerUp={handlePointerUp}
         onPointerMove={handlePointerMove}>
      
      {/* Header */}
      <header className="bg-white p-3 shadow-sm flex items-center justify-between z-10">
        <div className="flex items-center gap-2">
           <div className="bg-indigo-500 text-white p-2 rounded-lg">
             <Plus size={24} strokeWidth={3} />
           </div>
           <h1 className="text-xl font-bold text-slate-700 tracking-wide">數學習作：花片加減法</h1>
        </div>
        
        <div className="flex gap-2">
           <button 
             onClick={handleScreenshot}
             className="flex items-center gap-2 bg-pink-500 hover:bg-pink-600 text-white px-4 py-2 rounded-full font-bold shadow-sm transition-all active:scale-95"
           >
             <Download size={20} />
             <span>下載成果</span>
           </button>
        </div>
      </header>

      <div className="flex-1 flex overflow-hidden">
        {/* Sidebar Tools */}
        <aside className="w-20 bg-white shadow-md flex flex-col items-center py-4 gap-4 z-10 border-r border-slate-100 overflow-y-auto custom-scrollbar">
          
          <div className="flex flex-col gap-2 w-full px-2">
             <span className="text-xs text-center text-slate-400 font-bold mb-1">工具</span>
             
             <button 
               onClick={() => setMode('cursor')}
               className={`p-3 rounded-xl flex flex-col items-center gap-1 transition-all ${mode === 'cursor' ? 'bg-indigo-100 text-indigo-600 ring-2 ring-indigo-400' : 'text-slate-500 hover:bg-slate-100'}`}
             >
               <MousePointer2 size={24} />
               <span className="text-[10px] font-bold">移動</span>
             </button>

             <button 
               onClick={() => setMode('pen')}
               className={`p-3 rounded-xl flex flex-col items-center gap-1 transition-all ${mode === 'pen' ? 'bg-indigo-100 text-indigo-600 ring-2 ring-indigo-400' : 'text-slate-500 hover:bg-slate-100'}`}
             >
               <Pencil size={24} />
               <span className="text-[10px] font-bold">畫筆</span>
             </button>

             <button 
               onClick={() => setMode('eraser')}
               className={`p-3 rounded-xl flex flex-col items-center gap-1 transition-all ${mode === 'eraser' ? 'bg-indigo-100 text-indigo-600 ring-2 ring-indigo-400' : 'text-slate-500 hover:bg-slate-100'}`}
             >
               <Eraser size={24} />
               <span className="text-[10px] font-bold">橡皮擦</span>
             </button>
          </div>

          <div className="w-full border-t border-slate-100 my-1"></div>

          {/* AI Tools Section */}
          <div className="flex flex-col gap-2 w-full px-2 animate-fade-in">
             <span className="text-xs text-center text-purple-500 font-bold mb-1 flex items-center justify-center gap-1">
               <Sparkles size={12} /> AI 助教
             </span>
             
             <button 
               onClick={generateProblem}
               disabled={isAiLoading}
               className={`p-2 rounded-xl flex flex-col items-center gap-1 transition-all border border-purple-100 bg-purple-50 text-purple-600 hover:bg-purple-100 ${isAiLoading ? 'opacity-50 cursor-not-allowed' : ''}`}
             >
               <Sparkles size={20} />
               <span className="text-[10px] font-bold">魔法出題</span>
             </button>

             <button 
               onClick={analyzeBoard}
               disabled={isAiLoading}
               className={`p-2 rounded-xl flex flex-col items-center gap-1 transition-all border border-indigo-100 bg-indigo-50 text-indigo-600 hover:bg-indigo-100 ${isAiLoading ? 'opacity-50 cursor-not-allowed' : ''}`}
             >
               <Eye size={20} />
               <span className="text-[10px] font-bold">幫我檢查</span>
             </button>
          </div>

          <div className="w-full border-t border-slate-100 my-1"></div>

          {mode === 'pen' && (
            <div className="flex flex-col gap-2 w-full px-2 animate-fade-in">
               <span className="text-xs text-center text-slate-400 font-bold">顏色</span>
               <div className="flex flex-wrap justify-center gap-2">
                  {['#333333', '#ef4444', '#3b82f6', '#10b981'].map(c => (
                    <button
                      key={c}
                      onClick={() => setPenColor(c)}
                      className={`w-6 h-6 rounded-full border-2 ${penColor === c ? 'border-indigo-500 scale-110' : 'border-transparent'}`}
                      style={{ backgroundColor: c }}
                    />
                  ))}
               </div>
            </div>
          )}

          <div className="mt-auto flex flex-col gap-3 w-full px-2">
             <button 
                onClick={undoLastLine}
                className="p-2 text-slate-500 hover:bg-slate-100 rounded-lg flex flex-col items-center"
                title="復原筆畫"
             >
                <Undo size={20} />
                <span className="text-[10px]">復原</span>
             </button>
             <button 
                onClick={clearCanvas}
                className="p-2 text-red-400 hover:bg-red-50 rounded-lg flex flex-col items-center"
                title="清除筆跡"
             >
                <RefreshCcw size={20} />
                <span className="text-[10px]">清空筆跡</span>
             </button>
          </div>
        </aside>

        {/* Main Content Area */}
        <main className="flex-1 flex flex-col relative bg-slate-100 p-4">
           
           {/* Workspace (Whiteboard) */}
           <div 
             ref={stageRef}
             onPointerDown={handleStagePointerDown}
             className={`flex-1 bg-white rounded-3xl shadow-sm border border-slate-200 relative overflow-hidden touch-none ${mode === 'eraser' ? 'cursor-cell' : 'cursor-crosshair'}`}
             style={{
               backgroundImage: 'radial-gradient(#e5e7eb 1px, transparent 1px)',
               backgroundSize: '20px 20px'
             }}
           >
              {/* Layer 1: Flowers */}
              <div className="absolute inset-0 z-10">
                 {items.map(item => (
                   <Flower 
                     key={item.id} 
                     {...item} 
                     mode={mode}
                     onPointerDown={handlePointerDownItem}
                   />
                 ))}
              </div>

              {/* Layer 2: Drawing Canvas */}
              <canvas
                ref={canvasRef}
                className={`absolute inset-0 z-20 ${mode === 'cursor' ? 'pointer-events-none' : 'pointer-events-auto'}`}
              />

              {/* Layer 3: AI Message Bubble */}
              {aiMessage && (
                <div className="absolute top-4 left-1/2 -translate-x-1/2 z-30 max-w-[80%] animate-bounce-in">
                  <div className="bg-white/95 backdrop-blur-sm border-2 border-purple-200 shadow-xl rounded-2xl p-4 pr-10 relative">
                    <div className="flex items-start gap-3">
                      <div className="bg-purple-100 p-2 rounded-full shrink-0">
                        <Sparkles className="text-purple-500" size={20} />
                      </div>
                      <div className="space-y-2">
                         <p className="text-lg text-slate-700 font-medium leading-relaxed">
                           {aiMessage}
                         </p>
                         {audioUrl && (
                           <button 
                             onClick={() => audioRef.current?.play()}
                             className="flex items-center gap-2 text-xs font-bold text-indigo-500 hover:text-indigo-600 bg-indigo-50 px-2 py-1 rounded-lg w-fit"
                           >
                             <Volume2 size={14} /> 再聽一次
                           </button>
                         )}
                      </div>
                    </div>
                    <button 
                      onClick={() => { setAiMessage(null); setAudioUrl(null); }}
                      className="absolute top-2 right-2 text-slate-400 hover:text-slate-600 bg-slate-100 hover:bg-slate-200 rounded-full p-1"
                    >
                      <X size={16} />
                    </button>
                  </div>
                  <div className="w-4 h-4 bg-white border-b-2 border-r-2 border-purple-200 transform rotate-45 absolute left-1/2 -bottom-2 -translate-x-1/2"></div>
                </div>
              )}
              
              <audio ref={audioRef} src={audioUrl || ""} />

              {/* Empty State Hint */}
              {items.length === 0 && lines.length === 0 && !aiMessage && (
                <div className="absolute inset-0 flex items-center justify-center opacity-30 pointer-events-none select-none">
                   <div className="text-center">
                     <p className="text-4xl font-bold text-slate-300 mb-2">從下方加入花片</p>
                     <p className="text-xl text-slate-300">或使用 AI 魔法出題 ✨</p>
                   </div>
                </div>
              )}
           </div>

           {/* Bottom Controls (Flower Generator) */}
           <div className="h-24 mt-4 bg-white rounded-2xl shadow-sm p-2 flex items-center justify-between px-6 gap-8">
              
              <div className="flex items-center gap-6">
                 {/* Red Generator */}
                 <div className="flex flex-col items-center gap-1 group">
                    <div className="bg-red-50 p-2 rounded-xl flex gap-2 border border-red-100">
                       <button 
                         onClick={() => addFlowers('red', 1)}
                         className="w-16 h-16 bg-white rounded-lg shadow-sm border border-red-100 flex items-center justify-center hover:bg-red-50 active:scale-95 transition-all relative overflow-hidden"
                       >
                         <div className="w-8 h-8 rounded-full bg-red-500 border-2 border-white shadow-sm ring-1 ring-red-200"></div>
                         <div className="absolute inset-0 flex items-center justify-center opacity-0 hover:opacity-100 bg-red-500/10 transition-opacity">
                            <Plus className="text-red-500" />
                         </div>
                         <span className="absolute text-[10px] font-bold text-red-800 bottom-1">增加</span>
                       </button>
                    </div>
                 </div>

                 {/* Blue Generator */}
                 <div className="flex flex-col items-center gap-1 group">
                    <div className="bg-blue-50 p-2 rounded-xl flex gap-2 border border-blue-100">
                       <button 
                         onClick={() => addFlowers('blue', 1)}
                         className="w-16 h-16 bg-white rounded-lg shadow-sm border border-blue-100 flex items-center justify-center hover:bg-blue-50 active:scale-95 transition-all relative overflow-hidden"
                       >
                         <div className="w-8 h-8 rounded-full bg-blue-500 border-2 border-white shadow-sm ring-1 ring-blue-200"></div>
                         <div className="absolute inset-0 flex items-center justify-center opacity-0 hover:opacity-100 bg-blue-500/10 transition-opacity">
                            <Plus className="text-blue-500" />
                         </div>
                         <span className="absolute text-[10px] font-bold text-blue-800 bottom-1">增加</span>
                       </button>
                    </div>
                 </div>
              </div>

              {/* Trash */}
              <div className="flex items-center gap-4">
                 <div className="h-12 w-[1px] bg-slate-200 mx-2"></div>
                 <button 
                   onClick={clearItems}
                   className="flex flex-col items-center justify-center w-16 h-16 rounded-xl text-slate-400 hover:text-red-500 hover:bg-red-50 transition-colors"
                   title="清除所有花片"
                 >
                    <Trash2 size={28} />
                    <span className="text-xs font-bold mt-1">清空花片</span>
                 </button>
              </div>

           </div>
        </main>
      </div>
    </div>
  );
};

export default MathFlowerCounters;
