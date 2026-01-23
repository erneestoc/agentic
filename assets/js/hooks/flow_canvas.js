// Flow Canvas Hook - Professional drag-and-drop workflow canvas
// Features: Bezier curved edges, zoom/pan, smooth animations

const FlowCanvas = {
  mounted() {
    this.nodes = JSON.parse(this.el.dataset.nodes || '[]')
    this.edges = JSON.parse(this.el.dataset.edges || '[]')
    this.selectedNode = null
    this.selectedEdge = null
    this.dragging = null
    this.panning = null
    this.connecting = null
    this.pan = { x: 50, y: 50 }
    this.scale = 1
    this.minScale = 0.25
    this.maxScale = 2
    this.nodeWidth = 220
    this.nodeHeight = 80

    this.render()
    this.setupEventListeners()

    // Handle events from LiveView
    this.handleEvent("node_added", ({ node }) => {
      this.nodes.push(node)
      this.render()
    })

    this.handleEvent("node_deleted", ({ id }) => {
      this.nodes = this.nodes.filter(n => n.id !== id)
      this.edges = this.edges.filter(e => e.source !== id && e.target !== id)
      this.selectedNode = null
      this.render()
    })

    this.handleEvent("edge_deleted", ({ id }) => {
      this.edges = this.edges.filter(e => e.id !== id)
      this.selectedEdge = null
      this.render()
    })

    this.handleEvent("edge_added", ({ edge }) => {
      this.edges.push(edge)
      this.render()
    })
  },

  setupEventListeners() {
    const canvas = this.el

    // Prevent default drag behavior
    canvas.addEventListener('dragover', (e) => {
      e.preventDefault()
      e.dataTransfer.dropEffect = 'copy'
    })

    // Handle drop of new nodes
    canvas.addEventListener('drop', (e) => {
      e.preventDefault()
      const nodeType = e.dataTransfer.getData('application/node-type')
      if (nodeType) {
        const rect = canvas.getBoundingClientRect()
        const x = (e.clientX - rect.left - this.pan.x) / this.scale
        const y = (e.clientY - rect.top - this.pan.y) / this.scale
        this.pushEvent("add_node", { type: nodeType, position: { x, y } })
      }
    })

    // Mouse wheel zoom
    canvas.addEventListener('wheel', (e) => {
      e.preventDefault()
      const rect = canvas.getBoundingClientRect()
      const mouseX = e.clientX - rect.left
      const mouseY = e.clientY - rect.top

      const delta = e.deltaY > 0 ? 0.9 : 1.1
      const newScale = Math.min(this.maxScale, Math.max(this.minScale, this.scale * delta))

      if (newScale !== this.scale) {
        const scaleChange = newScale / this.scale
        this.pan.x = mouseX - (mouseX - this.pan.x) * scaleChange
        this.pan.y = mouseY - (mouseY - this.pan.y) * scaleChange
        this.scale = newScale
        this.render()
      }
    }, { passive: false })

    // Mouse down - start drag, pan, or connection
    canvas.addEventListener('mousedown', (e) => {
      // Ignore if clicking on controls
      if (e.target.closest('.flow-controls')) return

      const rect = canvas.getBoundingClientRect()
      const screenX = e.clientX - rect.left
      const screenY = e.clientY - rect.top

      // Check for handle click (connection start)
      const handle = e.target.closest('.flow-node-handle')
      if (handle) {
        e.preventDefault()
        e.stopPropagation()
        const nodeEl = handle.closest('.flow-node')
        this.connecting = {
          sourceNodeId: nodeEl.dataset.id,
          sourceHandle: handle.dataset.handleId,
          sourceType: handle.dataset.handleType,
          startX: screenX,
          startY: screenY
        }
        return
      }

      // Check for delete button
      const deleteBtn = e.target.closest('.flow-node-delete')
      if (deleteBtn) {
        e.stopPropagation()
        this.pushEvent("delete_node", { id: deleteBtn.dataset.deleteNode })
        return
      }

      // Check for node click (drag or select)
      const nodeEl = e.target.closest('.flow-node')
      if (nodeEl) {
        e.preventDefault()
        const node = this.nodes.find(n => n.id === nodeEl.dataset.id)
        if (node) {
          this.dragging = {
            nodeId: node.id,
            startX: screenX,
            startY: screenY,
            originalX: node.position.x,
            originalY: node.position.y
          }
          this.selectNode(node.id)
        }
        return
      }

      // Check for edge click
      const edgePath = e.target.closest('.flow-edge-clickable')
      if (edgePath) {
        this.selectNode(null)
        this.selectEdge(edgePath.dataset.id)
        return
      }

      // Canvas background - start panning or deselect
      if (e.button === 0) {
        if (e.altKey || e.target.classList.contains('flow-canvas-bg')) {
          e.preventDefault()
          this.panning = {
            startX: e.clientX,
            startY: e.clientY,
            startPanX: this.pan.x,
            startPanY: this.pan.y
          }
        } else {
          this.selectNode(null)
          this.selectEdge(null)
        }
      }
    })

    // Mouse move - drag, pan, or draw connection
    document.addEventListener('mousemove', (e) => {
      const rect = canvas.getBoundingClientRect()
      const screenX = e.clientX - rect.left
      const screenY = e.clientY - rect.top

      if (this.dragging) {
        const dx = (screenX - this.dragging.startX) / this.scale
        const dy = (screenY - this.dragging.startY) / this.scale
        const node = this.nodes.find(n => n.id === this.dragging.nodeId)
        if (node) {
          node.position.x = this.dragging.originalX + dx
          node.position.y = this.dragging.originalY + dy
          this.render()
        }
      }

      if (this.panning) {
        this.pan.x = this.panning.startPanX + (e.clientX - this.panning.startX)
        this.pan.y = this.panning.startPanY + (e.clientY - this.panning.startY)
        this.render()
      }

      if (this.connecting) {
        this.connecting.currentX = screenX
        this.connecting.currentY = screenY
        this.renderTempEdge()
      }
    })

    // Mouse up - end drag, pan, or connection
    document.addEventListener('mouseup', (e) => {
      if (this.dragging) {
        const node = this.nodes.find(n => n.id === this.dragging.nodeId)
        if (node) {
          this.pushEvent("nodes_change", {
            nodes: [{ id: node.id, position: node.position }]
          })
        }
        this.dragging = null
      }

      if (this.panning) {
        this.panning = null
      }

      if (this.connecting) {
        // Check if dropped on a handle
        const handle = document.elementFromPoint(e.clientX, e.clientY)?.closest('.flow-node-handle')
        if (handle && handle.dataset.handleType !== this.connecting.sourceType) {
          const targetNodeId = handle.closest('.flow-node').dataset.id
          if (this.connecting.sourceType === 'output') {
            this.pushEvent("connect", {
              source: this.connecting.sourceNodeId,
              target: targetNodeId,
              sourceHandle: this.connecting.sourceHandle,
              targetHandle: handle.dataset.handleId
            })
          } else {
            this.pushEvent("connect", {
              source: targetNodeId,
              target: this.connecting.sourceNodeId,
              sourceHandle: handle.dataset.handleId,
              targetHandle: this.connecting.sourceHandle
            })
          }
        }
        this.connecting = null
        this.removeTempEdge()
      }
    })

    // Keyboard delete
    document.addEventListener('keydown', (e) => {
      if (e.target.tagName === 'INPUT' || e.target.tagName === 'TEXTAREA') return

      if (e.key === 'Delete' || e.key === 'Backspace') {
        if (this.selectedNode) {
          e.preventDefault()
          this.pushEvent("delete_node", { id: this.selectedNode })
        } else if (this.selectedEdge) {
          e.preventDefault()
          this.pushEvent("delete_edge", { id: this.selectedEdge })
        }
      }
    })
  },

  selectNode(id) {
    this.selectedNode = id
    this.selectedEdge = null
    if (id) {
      this.pushEvent("select_node", { id })
    } else {
      this.pushEvent("select_node", { id: null })
    }
    this.render()
  },

  selectEdge(id) {
    this.selectedEdge = id
    this.selectedNode = null
    this.pushEvent("select_node", { id: null })
    this.render()
  },

  // Convert viewport coords to screen coords
  toScreen(x, y) {
    return {
      x: x * this.scale + this.pan.x,
      y: y * this.scale + this.pan.y
    }
  },

  // Get bezier path for an edge
  getEdgePath(sourceNode, targetNode) {
    const x1 = sourceNode.position.x + this.nodeWidth
    const y1 = sourceNode.position.y + this.nodeHeight / 2
    const x2 = targetNode.position.x
    const y2 = targetNode.position.y + this.nodeHeight / 2

    const dx = Math.abs(x2 - x1)
    const cp = Math.min(dx * 0.5, 100)

    return `M ${x1} ${y1} C ${x1 + cp} ${y1}, ${x2 - cp} ${y2}, ${x2} ${y2}`
  },

  renderTempEdge() {
    let tempEdge = this.el.querySelector('.temp-edge')
    if (!tempEdge) {
      const svg = this.el.querySelector('.flow-edges-overlay')
      if (!svg) return
      tempEdge = document.createElementNS('http://www.w3.org/2000/svg', 'path')
      tempEdge.classList.add('temp-edge')
      tempEdge.setAttribute('fill', 'none')
      tempEdge.setAttribute('stroke', '#3b82f6')
      tempEdge.setAttribute('stroke-width', '2')
      tempEdge.setAttribute('stroke-dasharray', '6,4')
      svg.appendChild(tempEdge)
    }

    const { startX, startY, currentX, currentY } = this.connecting
    const dx = Math.abs(currentX - startX)
    const cp = Math.min(dx * 0.5, 80)
    const path = `M ${startX} ${startY} C ${startX + cp} ${startY}, ${currentX - cp} ${currentY}, ${currentX} ${currentY}`
    tempEdge.setAttribute('d', path)
  },

  removeTempEdge() {
    const tempEdge = this.el.querySelector('.temp-edge')
    if (tempEdge) tempEdge.remove()
  },

  zoomIn() {
    const rect = this.el.getBoundingClientRect()
    const centerX = rect.width / 2
    const centerY = rect.height / 2
    const newScale = Math.min(this.maxScale, this.scale * 1.25)
    const scaleChange = newScale / this.scale
    this.pan.x = centerX - (centerX - this.pan.x) * scaleChange
    this.pan.y = centerY - (centerY - this.pan.y) * scaleChange
    this.scale = newScale
    this.render()
  },

  zoomOut() {
    const rect = this.el.getBoundingClientRect()
    const centerX = rect.width / 2
    const centerY = rect.height / 2
    const newScale = Math.max(this.minScale, this.scale / 1.25)
    const scaleChange = newScale / this.scale
    this.pan.x = centerX - (centerX - this.pan.x) * scaleChange
    this.pan.y = centerY - (centerY - this.pan.y) * scaleChange
    this.scale = newScale
    this.render()
  },

  resetView() {
    this.scale = 1
    this.pan = { x: 50, y: 50 }
    this.render()
  },

  fitToView() {
    if (this.nodes.length === 0) return
    const rect = this.el.getBoundingClientRect()
    const padding = 100

    let minX = Infinity, minY = Infinity, maxX = -Infinity, maxY = -Infinity
    this.nodes.forEach(n => {
      minX = Math.min(minX, n.position.x)
      minY = Math.min(minY, n.position.y)
      maxX = Math.max(maxX, n.position.x + this.nodeWidth)
      maxY = Math.max(maxY, n.position.y + this.nodeHeight)
    })

    const contentW = maxX - minX
    const contentH = maxY - minY
    const scaleX = (rect.width - padding) / contentW
    const scaleY = (rect.height - padding) / contentH
    this.scale = Math.min(Math.max(Math.min(scaleX, scaleY), this.minScale), this.maxScale)

    this.pan.x = (rect.width - contentW * this.scale) / 2 - minX * this.scale
    this.pan.y = (rect.height - contentH * this.scale) / 2 - minY * this.scale
    this.render()
  },

  getCategoryStyles(color) {
    const styles = {
      emerald: { border: '#10b981', bg: '#ecfdf5', text: '#047857' },
      purple: { border: '#a855f7', bg: '#faf5ff', text: '#7e22ce' },
      amber: { border: '#f59e0b', bg: '#fffbeb', text: '#b45309' },
      blue: { border: '#3b82f6', bg: '#eff6ff', text: '#1d4ed8' },
      rose: { border: '#f43f5e', bg: '#fff1f2', text: '#be123c' },
      gray: { border: '#6b7280', bg: '#f9fafb', text: '#374151' }
    }
    return styles[color] || styles.gray
  },

  render() {
    // Build edges SVG paths in viewport coordinates
    const edgePaths = this.edges.map(edge => {
      const sourceNode = this.nodes.find(n => n.id === edge.source)
      const targetNode = this.nodes.find(n => n.id === edge.target)
      if (!sourceNode || !targetNode) return null

      const path = this.getEdgePath(sourceNode, targetNode)
      const selected = this.selectedEdge === edge.id

      return { id: edge.id, path, selected }
    }).filter(Boolean)

    // Build nodes HTML
    const nodesHtml = this.nodes.map(node => {
      const styles = this.getCategoryStyles(node.data?.category_color)
      const selected = this.selectedNode === node.id
      const { x, y } = node.position

      return `
        <div
          class="flow-node absolute rounded-xl cursor-grab select-none ${selected ? 'ring-2 ring-blue-500 ring-offset-2' : ''}"
          style="
            left: ${x}px; top: ${y}px;
            width: ${this.nodeWidth}px;
            border: 2px solid ${styles.border};
            background: ${styles.bg};
            box-shadow: 0 4px 12px rgba(0,0,0,0.1);
          "
          data-id="${node.id}"
        >
          ${selected ? `
            <button class="flow-node-delete absolute -top-2 -right-2 w-5 h-5 bg-red-500 text-white rounded-full flex items-center justify-center hover:bg-red-600 shadow z-10" data-delete-node="${node.id}">
              <svg class="w-3 h-3" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M6 18L18 6M6 6l12 12"/></svg>
            </button>
          ` : ''}
          <div class="px-3 py-2 border-b" style="border-color: ${styles.border}30">
            <div class="font-semibold text-sm truncate" style="color: ${styles.text}">${node.data?.label || node.type}</div>
          </div>
          ${node.data?.description ? `<div class="px-3 py-2 text-xs text-gray-500 line-clamp-2">${node.data.description}</div>` : ''}
          ${(node.data?.inputs?.length > 0) ? `
            <div class="absolute left-0 top-1/2 -translate-x-1/2 -translate-y-1/2 flex flex-col gap-2">
              ${node.data.inputs.map(inp => `
                <div class="flow-node-handle group relative w-3 h-3 rounded-full cursor-crosshair" style="background:${styles.border};border:2px solid white;box-shadow:0 1px 3px rgba(0,0,0,0.2)" data-handle-type="input" data-handle-id="${inp}">
                  <div class="handle-tooltip opacity-0 group-hover:opacity-100 absolute right-full mr-2 top-1/2 -translate-y-1/2 bg-gray-900 text-white text-xs px-2 py-1 rounded whitespace-nowrap pointer-events-none transition-opacity z-50">${inp}</div>
                </div>
              `).join('')}
            </div>
          ` : ''}
          ${(node.data?.outputs?.length > 0) ? `
            <div class="absolute right-0 top-1/2 translate-x-1/2 -translate-y-1/2 flex flex-col gap-2">
              ${node.data.outputs.map(out => `
                <div class="flow-node-handle group relative w-3 h-3 rounded-full cursor-crosshair" style="background:${styles.border};border:2px solid white;box-shadow:0 1px 3px rgba(0,0,0,0.2)" data-handle-type="output" data-handle-id="${out}">
                  <div class="handle-tooltip opacity-0 group-hover:opacity-100 absolute left-full ml-2 top-1/2 -translate-y-1/2 bg-gray-900 text-white text-xs px-2 py-1 rounded whitespace-nowrap pointer-events-none transition-opacity z-50">${out}</div>
                </div>
              `).join('')}
            </div>
          ` : ''}
        </div>
      `
    }).join('')

    // Edges in viewport coords
    const edgesSvg = edgePaths.map(e => `
      <g class="flow-edge-group" data-id="${e.id}">
        <path class="flow-edge-clickable cursor-pointer" d="${e.path}" fill="none" stroke="transparent" stroke-width="15" data-id="${e.id}"/>
        <path d="${e.path}" fill="none" stroke="${e.selected ? '#3b82f6' : '#94a3b8'}" stroke-width="${e.selected ? 2.5 : 2}"/>
        <path d="${e.path}" fill="none" stroke="${e.selected ? '#3b82f6' : '#94a3b8'}" stroke-width="${e.selected ? 2.5 : 2}" marker-end="url(#arrow${e.selected ? '-sel' : ''})"/>
      </g>
    `).join('')

    this.el.innerHTML = `
      <div class="flow-canvas-bg absolute inset-0 cursor-grab" style="background:#1e293b;background-image:radial-gradient(#334155 1px,transparent 1px);background-size:20px 20px">
        <!-- Viewport -->
        <div class="flow-viewport absolute" style="transform-origin:0 0;transform:translate(${this.pan.x}px,${this.pan.y}px) scale(${this.scale})">
          <svg class="absolute" style="width:10000px;height:10000px;overflow:visible">
            <defs>
              <marker id="arrow" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto"><polygon points="0 0,8 3,0 6" fill="#94a3b8"/></marker>
              <marker id="arrow-sel" markerWidth="8" markerHeight="6" refX="7" refY="3" orient="auto"><polygon points="0 0,8 3,0 6" fill="#3b82f6"/></marker>
            </defs>
            ${edgesSvg}
          </svg>
          ${nodesHtml}
        </div>

        <!-- Overlay SVG for temp edges (screen coords) -->
        <svg class="flow-edges-overlay absolute inset-0 w-full h-full pointer-events-none" style="overflow:visible"></svg>

        <!-- Controls -->
        <div class="flow-controls absolute top-4 right-4 flex flex-col gap-1 bg-gray-800/90 rounded-lg p-1.5 shadow-lg border border-gray-700 z-50">
          <button onclick="window.flowCanvas.zoomIn()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Zoom In">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M12 6v12m6-6H6"/></svg>
          </button>
          <div class="zoom-level text-center text-xs text-gray-400 py-0.5">${Math.round(this.scale * 100)}%</div>
          <button onclick="window.flowCanvas.zoomOut()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Zoom Out">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M18 12H6"/></svg>
          </button>
          <div class="border-t border-gray-700 my-0.5"></div>
          <button onclick="window.flowCanvas.fitToView()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Fit">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 8V4m0 0h4M4 4l5 5m11-1V4m0 0h-4m4 0l-5 5M4 16v4m0 0h4m-4 0l5-5m11 5v-4m0 4h-4m4 0l-5-5"/></svg>
          </button>
          <button onclick="window.flowCanvas.resetView()" class="w-7 h-7 flex items-center justify-center text-gray-300 hover:text-white hover:bg-gray-700 rounded" title="Reset">
            <svg class="w-4 h-4" fill="none" stroke="currentColor" viewBox="0 0 24 24"><path stroke-linecap="round" stroke-linejoin="round" stroke-width="2" d="M4 4v5h.582m15.356 2A8.001 8.001 0 004.582 9m0 0H9m11 11v-5h-.581m0 0a8.003 8.003 0 01-15.357-2m15.357 2H15"/></svg>
          </button>
        </div>

        <div class="absolute bottom-3 right-3 text-xs text-gray-500 z-50">Scroll to zoom • Drag background to pan</div>
      </div>
    `

    window.flowCanvas = this
  }
}

const DraggableNode = {
  mounted() {
    this.el.addEventListener('dragstart', (e) => {
      e.dataTransfer.setData('application/node-type', this.el.dataset.nodeType)
      e.dataTransfer.effectAllowed = 'copy'
    })
  }
}

export { FlowCanvas, DraggableNode }
