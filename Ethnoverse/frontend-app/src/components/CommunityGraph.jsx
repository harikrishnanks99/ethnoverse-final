import React, { useEffect, useState, useRef } from 'react';
import ForceGraph2D from 'react-force-graph-2d';
import api from '../api/axios';
import { Target, Plus, Minus } from 'lucide-react';

const CommunityGraph = ({ communityId }) => {
    const fgRef = useRef();
    const containerRef = useRef();
    const [dimensions, setDimensions] = useState({ width: 800, height: 600 });
    const [graphData, setGraphData] = useState({ nodes: [], links: [] });
    const [loading, setLoading] = useState(true);
    const [hoverNode, setHoverNode] = useState(null);

    const getColorForLabel = (label) => {
        const colors = {
            'Community': '#312e81',     // Dark Blue
            'Person': '#2DD4BF',        // Teal
            'Event': '#F87171',         // Red
            'Location': '#FBBF24',      // Yellow
            'Concept': '#A78BFA',       // Purple
            'Document': '#3b82f6',      // Blue
            'Audio': '#f43f5e',         // Rose
        };
        return colors[label] || '#94a3b8'; // Slate Default
    };

    useEffect(() => {
        const fetchGraph = async () => {
            try {
                const res = await api.get(`/ai/graph/${communityId}`);
                
                const edges = res.data.edges || res.data.relationships || [];
                const nodes = res.data.nodes || [];

                if (nodes.length > 0) {
                    const formatted = {
                        nodes: nodes.map(n => {
                            const label = n.labels && n.labels.length > 0 ? n.labels[0] : 'Entity';
                            let nodeVal = 10;
                            if(label === 'Community') nodeVal = 20;
                            if(label === 'Concept') nodeVal = 16;
                            
                            return { 
                                id: n.id, 
                                ...n.properties, 
                                group: label,
                                val: nodeVal,
                                color: getColorForLabel(label),
                                name: n.properties?.name || n.properties?.title || n.id,
                                type: label.toUpperCase(),
                                description: n.properties?.description || n.properties?.content || ''
                            };
                        }),
                        links: edges.map(e => ({ 
                            source: e.source, 
                            target: e.target, 
                            ...e.properties,
                            color: '#cbd5e1'
                        }))
                    };
                    setGraphData(formatted);
                } else {
                    setGraphData({ nodes: [], links: [] });
                }
            } catch (error) {
                console.error("Failed to fetch community graph:", error);
            } finally {
                setLoading(false);
            }
        };

        if (communityId) {
            fetchGraph();
        }
    }, [communityId]);

    useEffect(() => {
        if (fgRef.current && !loading && graphData.nodes.length > 0) {
            fgRef.current.d3Force('charge').strength(-400).distanceMax(500);
            fgRef.current.d3Force('link').distance(80);
            fgRef.current.d3ReheatSimulation();
        }
    }, [graphData, loading]);

    useEffect(() => {
        const updateDimensions = () => {
            if (containerRef.current) {
                setDimensions({
                    width: containerRef.current.offsetWidth,
                    height: containerRef.current.offsetHeight
                });
            }
        };
        updateDimensions();
        setTimeout(updateDimensions, 100);
        window.addEventListener('resize', updateDimensions);
        return () => window.removeEventListener('resize', updateDimensions);
    }, []);

    const renderNodeIcon = (node, ctx, globalScale) => {
        const size = node.val;
        const isHovered = node === hoverNode;
        
        ctx.beginPath();
        ctx.arc(node.x, node.y, size, 0, 2 * Math.PI, false);
        ctx.fillStyle = 'white';
        ctx.fill();
        ctx.lineWidth = 2;
        ctx.strokeStyle = node.color;
        ctx.stroke();

        if (isHovered) {
            ctx.beginPath();
            ctx.arc(node.x, node.y, size + 8, 0, 2 * Math.PI, false);
            ctx.fillStyle = 'rgba(224, 231, 255, 0.4)'; 
            ctx.fill();
        }

        const fontSize = 12/globalScale;
        ctx.font = `600 ${fontSize}px Inter, sans-serif`;
        ctx.textAlign = 'center';
        ctx.textBaseline = 'top';
        ctx.fillStyle = '#1e293b';
        ctx.fillText(node.name || node.id, node.x, node.y + size + 4);
    };

    if (loading) return (
        <div style={{ height: '600px', display: 'flex', alignItems: 'center', justifyContent: 'center', backgroundColor: 'white', borderRadius: '16px', border: '1px solid #e2e8f0' }}>
            <div style={{ padding: '16px 32px', backgroundColor: '#1e1b4b', color: 'white', borderRadius: '30px', fontWeight: 600, fontSize: '0.95rem' }}>
                Querying Neo4j Archives...
            </div>
        </div>
    );

    return (
        <div 
            ref={containerRef}
            style={{ 
                height: '600px', 
                backgroundColor: 'white', 
                borderRadius: '16px', 
                border: '1px solid #e2e8f0', 
                position: 'relative',
                boxShadow: '0 4px 6px -1px rgba(0, 0, 0, 0.05)',
                overflow: 'hidden'
            }}
        >
            {graphData.nodes.length > 0 ? (
                <>
                    <ForceGraph2D
                        ref={fgRef}
                        width={dimensions.width}
                        height={dimensions.height}
                        graphData={graphData}
                        nodeCanvasObject={renderNodeIcon}
                        nodeRelSize={8}
                        linkWidth={1}
                        linkColor={link => link.color || '#cbd5e1'}
                        d3AlphaDecay={0.02}
                        d3VelocityDecay={0.3}
                        onNodeHover={node => setHoverNode(node || null)}
                        onEngineStop={() => fgRef.current?.zoomToFit(400, 50)}
                        cooldownTicks={150}
                    />
                    
                    <div style={{ position: 'absolute', bottom: '24px', left: '24px', display: 'flex', flexDirection: 'column', gap: '8px', zIndex: 10 }}>
                        <button onClick={() => { if(fgRef.current) fgRef.current.zoom(fgRef.current.zoom() * 1.5, 400); }} style={{ width: '44px', height: '44px', borderRadius: '50%', background: 'white', border: '1px solid #e2e8f0', boxShadow: '0 4px 10px rgba(0,0,0,0.08)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                            <Plus size={20} color="#475569" />
                        </button>
                        <button onClick={() => { if(fgRef.current) fgRef.current.zoom(fgRef.current.zoom() / 1.5, 400); }} style={{ width: '44px', height: '44px', borderRadius: '50%', background: 'white', border: '1px solid #e2e8f0', boxShadow: '0 4px 10px rgba(0,0,0,0.08)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                            <Minus size={20} color="#475569" />
                        </button>
                        <button onClick={() => fgRef.current?.zoomToFit(400)} style={{ width: '44px', height: '44px', borderRadius: '50%', background: 'white', border: '1px solid #e2e8f0', boxShadow: '0 4px 10px rgba(0,0,0,0.08)', cursor: 'pointer', display: 'flex', alignItems: 'center', justifyContent: 'center', marginTop: '8px' }}>
                            <Target size={20} color="#475569" />
                        </button>
                    </div>
                </>
            ) : (
                <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', height: '100%', flexDirection: 'column', gap: '16px' }}>
                    <Target size={48} color="#cbd5e1" />
                    <p style={{ color: '#64748b', fontSize: '1.1rem', fontWeight: 500 }}>No knowledge graph data yet for this community.</p>
                </div>
            )}
        </div>
    );
};

export default CommunityGraph;
